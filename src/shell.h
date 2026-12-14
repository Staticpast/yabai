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
// Set "next" to the text and the other fields to zero. shell_next_line frees the words after the last line.
//

struct shell_word
{
    const char *text;
    int length;
};

struct shell_reader
{
    const char *next;

    // The current line, with its end.
    const char *line;
    bool is_plain;
    struct shell_word *words;

    // The state at the start of the next line.
    int blocks;
    int parentheses;
    int braces;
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

//
// NOTE: Counts the blocks. The word is the first word of a command, because "echo done" does not end a loop.
// Returns true if the next word can also be the first word of a command.
//

static bool shell_read_keyword(struct shell_reader *reader, struct shell_word word)
{
    static const char *const begin[]   = { "if", "while", "until", "for", "select", "case" };
    static const char *const end[]     = { "fi", "done", "esac" };
    static const char *const command[] = { "if", "while", "until", "then", "elif", "else", "do" };

    // NOTE: For example "done=1" is not a keyword.
    char after = word.text[word.length];
    if (after && !strchr(" \t\r\n;&|()<>\\", after)) return false;

    if (shell_word_is_in(word, begin, array_count(begin))) ++reader->blocks;
    if (shell_word_is_in(word, end, array_count(end)))     reader->blocks = max(0, reader->blocks - 1);
    return shell_word_is_in(word, command, array_count(command));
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
    if (!*reader->line) return false;

    if (reader->document_end) {
        shell_read_document_line(reader);
        return true;
    }

    const char *c = reader->line;
    char last = 0;
    char before_last = 0;
    bool is_command_start = true;
    bool is_plain = shell_is_word_char(*c) && !reader->blocks && !reader->parentheses && !reader->braces && !reader->quote && !reader->is_joined;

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
            switch (*c) {
            case '"':
            case '\'': reader->quote = *c;                                       break;
            case '(':  ++reader->parentheses;                                    break;
            case ')':  reader->parentheses = max(0, reader->parentheses - 1);    break;
            case '{':  ++reader->braces;                                         break;
            case '}':  reader->braces = max(0, reader->braces - 1);              break;
            }
            is_command_start = strchr(";&|(){!", *c) != NULL;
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
