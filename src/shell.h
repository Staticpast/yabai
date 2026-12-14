#ifndef SHELL_H
#define SHELL_H

//
// NOTE: Reads the lines of a shell script and finds the lines that have one plain command. A line is plain if:
//
//          1. It starts with a word at the first column.
//          2. It has only plain words and a comment. It has no variables, quotes or other commands.
//          3. The shell always runs it. It is not in a condition, a loop, a function, a string or a
//             here-document, and the line before it does not end with "&&", "||" or "|".
//
// This is not a full shell parser. If it does not understand a block, the lines after it are not plain, so
// the caller does not change them. A backslash continues a line. The functions do not use a file.
//
// Set "next" to the text and the other fields to zero. Read all lines, because shell_next_line frees the
// memory after the last line.
//

struct shell_word
{
    const char *text;
    int length;
};

enum shell_block_type
{
    SHELL_BLOCK_IF,
    SHELL_BLOCK_LOOP,
    SHELL_BLOCK_CASE,
    SHELL_BLOCK_PARENTHESIS,
    SHELL_BLOCK_BRACE
};

struct shell_block
{
    enum shell_block_type type;
    bool is_command;            // The block is a command, and not an argument, for example "$(date)".
};

struct shell_reader
{
    const char *next;

    // The current line, with its end.
    const char *line;
    bool is_independent;        // Only the third rule: the shell always runs the line.
    bool is_plain;
    struct shell_word *words;

    // The state at the start of the next line.
    struct shell_block *blocks; // The open blocks. The last one is the inner block.
    char quote;
    bool is_joined;             // The line before ends with "&&", "||" or "|".
    const char *document_end;   // The word that ends a here-document, or NULL.
    int document_end_length;
};

static inline bool shell_is_word_char(char c)
{
    return isalnum((unsigned char) c) || c == '_' || c == '-' || c == '.' || c == ':';
}

static inline bool shell_word_equals(struct shell_word word, const char *text)
{
    return (int) strlen(text) == word.length && strncmp(word.text, text, word.length) == 0;
}

static inline bool shell_word_is_in(struct shell_word word, const char *const *list, int count)
{
    for (int i = 0; i < count; ++i) {
        if (shell_word_equals(word, list[i])) return true;
    }
    return false;
}

static struct shell_word shell_read_word(const char *c)
{
    struct shell_word word = { .text = c };
    while (shell_is_word_char(c[word.length])) ++word.length;
    return word;
}

static bool shell_is_in_block(struct shell_reader *reader, enum shell_block_type type)
{
    return buf_len(reader->blocks) && buf_last(reader->blocks).type == type;
}

static void shell_begin_block(struct shell_reader *reader, enum shell_block_type type, bool is_command)
{
    struct shell_block block = { .type = type, .is_command = is_command };
    buf_push(reader->blocks, block);
}

//
// NOTE: Only the end of the inner block ends it. If the end does not match, the block stays open, and the
// lines after it are not plain.
//

static void shell_end_block(struct shell_reader *reader, enum shell_block_type type)
{
    if (shell_is_in_block(reader, type)) buf_del(reader->blocks, buf_len(reader->blocks) - 1);
}

//
// NOTE: Starts and ends the blocks. The word is the first word of a command, because "echo done" does not end
// a loop. Returns true if the next word can also be the first word of a command.
//

static bool shell_read_keyword(struct shell_reader *reader, struct shell_word word)
{
    static const struct { const char *word; enum shell_block_type type; bool is_end; } keyword[] =
    {
        { "if",     SHELL_BLOCK_IF,   false },
        { "fi",     SHELL_BLOCK_IF,   true  },
        { "for",    SHELL_BLOCK_LOOP, false },
        { "while",  SHELL_BLOCK_LOOP, false },
        { "until",  SHELL_BLOCK_LOOP, false },
        { "select", SHELL_BLOCK_LOOP, false },
        { "done",   SHELL_BLOCK_LOOP, true  },
        { "case",   SHELL_BLOCK_CASE, false },
        { "esac",   SHELL_BLOCK_CASE, true  }
    };

    // NOTE: "-p" is an option of "time".
    static const char *const before_command[] = { "if", "while", "until", "then", "elif", "else", "do", "time", "-p" };

    // NOTE: For example "done=1" is not a keyword.
    char after = word.text[word.length];
    if (after && !strchr(" \t\r\n;&|()<>\\", after)) return false;

    for (int i = 0; i < array_count(keyword); ++i) {
        if (!shell_word_equals(word, keyword[i].word)) continue;
        if (keyword[i].is_end) shell_end_block(reader, keyword[i].type);
        else                   shell_begin_block(reader, keyword[i].type, true);
    }

    return shell_word_is_in(word, before_command, array_count(before_command));
}

//
// NOTE: Reads a character that is not in a word or in quotes. Returns true if the next word can be the first
// word of a command.
//

static bool shell_read_symbol(struct shell_reader *reader, const char *c, bool is_command_start)
{
    switch (*c) {
    case ';':
    case '&':
    case '|':
    case '!':
        return true;
    case '(':
        // NOTE: "()" is the start of a function.
        shell_begin_block(reader, SHELL_BLOCK_PARENTHESIS, is_command_start || c[1] == ')');
        return true;
    case ')': {
        // NOTE: The pattern of a "case" can have a bracket that closes and no bracket that opens.
        bool is_command = shell_is_in_block(reader, SHELL_BLOCK_PARENTHESIS) && buf_last(reader->blocks).is_command;
        shell_end_block(reader, SHELL_BLOCK_PARENTHESIS);
        return is_command || shell_is_in_block(reader, SHELL_BLOCK_CASE);
    }
    case '{':
        // NOTE: "${x}" and "{a,b}" are not blocks.
        if (c > reader->line && c[-1] == '$')     return false;
        if (c[1] && !strchr(" \t\r\n\\(", c[1])) return false;
        shell_begin_block(reader, SHELL_BLOCK_BRACE, true);
        return true;
    case '}':
        if (!is_command_start) return false;
        shell_end_block(reader, SHELL_BLOCK_BRACE);
        return true;
    case '"':
    case '\'':
        reader->quote = *c;
        return false;
    default:
        return false;
    }
}

//
// NOTE: Reads the start of a here-document, from the first "<". "<<<" is a string, and "1 << 2" is a number.
//

static const char *shell_read_document_start(struct shell_reader *reader, const char *c)
{
    int count = strspn(c, "<");
    const char *end = c + count;
    if (count != 2) return end;

    if (*end == '-') ++end;
    end += strspn(end, " \t");

    const char *word = end + strspn(end, "'\"\\");
    int length = strcspn(word, " \t\r\n;&|()<>'\"");
    if (!length || isdigit((unsigned char) *word)) return c + count;

    reader->document_end = word;
    reader->document_end_length = length;
    end = word + length;
    return end + strspn(end, "'\"");
}

static void shell_read_document_line(struct shell_reader *reader)
{
    const char *c = reader->line;
    int length = strcspn(c, "\n");

    for (const char *end = c + length; c < end;) {
        struct shell_word word = shell_read_word(c);
        if (word.length) buf_push(reader->words, word);
        c += max(1, word.length);
    }

    int tabs = strspn(reader->line, "\t");
    bool is_end = length - tabs == reader->document_end_length && strncmp(reader->line + tabs, reader->document_end, reader->document_end_length) == 0;
    if (is_end) reader->document_end = NULL;

    reader->next = *c ? c + 1 : c;
}

//
// NOTE: Returns false after the last line. The words are valid until the next call. They are also the plain
// parts of a line that is not plain, for example "window_gap" in quotes.
//

static bool shell_next_line(struct shell_reader *reader)
{
    buf_free(reader->words);
    reader->words = NULL;
    reader->line = reader->next;
    reader->is_plain = false;
    reader->is_independent = !buf_len(reader->blocks) && !reader->quote && !reader->is_joined && !reader->document_end;

    if (!*reader->line) {
        buf_free(reader->blocks);
        reader->blocks = NULL;
        return false;
    }

    if (reader->document_end) {
        shell_read_document_line(reader);
        return true;
    }

    const char *c = reader->line;
    char last = 0;
    char before_last = 0;
    bool is_command_start = true;
    bool is_plain = shell_is_word_char(*c) && reader->is_independent;

    while (*c && *c != '\n') {
        if (c[0] == '\\' && c[1] == '\n') { c += 2; continue; }
        if (*c == ' ' || *c == '\t')      { c += 1; continue; }

        if (*c == '#' && !reader->quote && (c == reader->line || strchr(" \t;", c[-1]))) {
            c += strcspn(c, "\n");
            break;
        }

        before_last = last;
        last = *c;

        struct shell_word word = shell_read_word(c);
        if (word.length) {
            buf_push(reader->words, word);
            is_command_start = is_command_start && !reader->quote && shell_read_keyword(reader, word);
            c += word.length;
            continue;
        }

        is_plain = false;

        if (*c == '\\' && reader->quote != '\'' && c[1]) {
            // NOTE: The next character has no special meaning.
            is_command_start = false;
            c += 2;
        } else if (reader->quote) {
            if (*c == reader->quote) reader->quote = 0;
            c += 1;
        } else if (*c == '<') {
            c = shell_read_document_start(reader, c);
        } else {
            is_command_start = shell_read_symbol(reader, c, is_command_start);
            c += 1;
        }
    }

    // NOTE: An empty line or a comment does not end the command of the line before.
    if (last) reader->is_joined = !reader->quote && (last == '|' || (last == '&' && (before_last == '&' || before_last == '|')));

    reader->is_plain = is_plain;
    reader->next = *c ? c + 1 : c;
    return true;
}

#endif
