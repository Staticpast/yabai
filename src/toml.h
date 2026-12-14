#ifndef TOML_H
#define TOML_H

//
// NOTE: Reads a part of TOML and keeps the position of each value. A caller can then change one value and
// keep all other text, for example the comments. It reads:
//
//          1. Comments.
//          2. Keys without dots, bare or in quotes.
//          3. Strings on one line, integers, floats and booleans.
//          4. The headers of tables and of arrays of tables.
//
// All other syntax is an error with a line number, for example arrays, inline tables, dates and strings
// with more lines. The functions have no state and do not use a file.
//

enum toml_type
{
    TOML_STRING,
    TOML_LITERAL_STRING,
    TOML_INTEGER,
    TOML_FLOAT,
    TOML_BOOLEAN
};

#define TOML_ROOT (-1)

struct toml_item
{
    int table;              // An index into the tables, or TOML_ROOT.
    int line;
    int key_offset;         // Without the quotes.
    int key_length;
    enum toml_type type;
    int value_offset;       // With the quotes of a string.
    int value_length;
};

struct toml_table
{
    int line;
    int offset;             // The start of the line of the header.
    int name_offset;        // The text between the brackets.
    int name_length;
    bool is_array;
};

struct toml_document
{
    struct toml_item *items;
    struct toml_table *tables;
    const char *error;      // NULL if the text is correct.
    int error_line;
};

static inline bool toml_is_bare_key_char(char c)
{
    return isalnum((unsigned char) c) || c == '_' || c == '-';
}

static inline bool toml_is_value_end(char c)
{
    return c == '\0' || c == '\n' || c == '\r' || c == ' ' || c == '\t' || c == '#';
}

static inline const char *toml_skip_blanks(const char *c)
{
    while (*c == ' ' || *c == '\t') ++c;
    return c;
}

static int toml_digits(const char *c, int length, bool (*is_digit)(char))
{
    int count = 0;
    while (count < length && (is_digit(c[count]) || (c[count] == '_' && count > 0 && count + 1 < length && is_digit(c[count - 1]) && is_digit(c[count + 1])))) ++count;
    return count;
}

static bool toml_is_decimal(char c) { return c >= '0' && c <= '9'; }
static bool toml_is_hex(char c)     { return isxdigit((unsigned char) c); }
static bool toml_is_octal(char c)   { return c >= '0' && c <= '7'; }
static bool toml_is_binary(char c)  { return c == '0' || c == '1'; }

//
// NOTE: Finds the type of a number. An integer can have a base, for example 0xff.
//

static bool toml_number_type(const char *c, int length, enum toml_type *type)
{
    if (length > 2 && c[0] == '0' && (c[1] == 'x' || c[1] == 'o' || c[1] == 'b')) {
        bool (*is_digit)(char) = c[1] == 'x' ? toml_is_hex : c[1] == 'o' ? toml_is_octal : toml_is_binary;
        *type = TOML_INTEGER;
        return toml_digits(c + 2, length - 2, is_digit) == length - 2;
    }

    int at = (length > 0 && (c[0] == '+' || c[0] == '-')) ? 1 : 0;
    int digits = toml_digits(c + at, length - at, toml_is_decimal);
    if (!digits || (digits > 1 && c[at] == '0')) return false;
    at += digits;

    *type = TOML_INTEGER;
    if (at == length) return true;
    *type = TOML_FLOAT;

    if (c[at] == '.') {
        digits = toml_digits(c + at + 1, length - at - 1, toml_is_decimal);
        if (!digits) return false;
        at += digits + 1;
    }

    if (at < length && (c[at] == 'e' || c[at] == 'E')) {
        ++at;
        if (at < length && (c[at] == '+' || c[at] == '-')) ++at;
        digits = toml_digits(c + at, length - at, toml_is_decimal);
        if (!digits) return false;
        at += digits;
    }

    return at == length;
}

static int toml_put_utf8(uint32_t code, char *out)
{
    if (code < 0x80)    { out[0] = code; return 1; }
    if (code < 0x800)   { out[0] = 0xc0 | (code >> 6);  out[1] = 0x80 | (code & 0x3f); return 2; }
    if (code < 0x10000) { out[0] = 0xe0 | (code >> 12); out[1] = 0x80 | ((code >> 6) & 0x3f);  out[2] = 0x80 | (code & 0x3f); return 3; }
    out[0] = 0xf0 | (code >> 18); out[1] = 0x80 | ((code >> 12) & 0x3f); out[2] = 0x80 | ((code >> 6) & 0x3f); out[3] = 0x80 | (code & 0x3f);
    return 4;
}

//
// NOTE: Reads a string in double quotes, from the first character after the quote. Returns the length up to
// the last quote, or -1 if the string is not correct. The buffer can be NULL.
//

static int toml_read_string(const char *c, char *buffer, int size)
{
    int used = 0;
    const char *start = c;

    for (; *c != '"'; ++c) {
        char bytes[4] = { *c };
        int count = 1;

        if (*c == '\0' || *c == '\n' || *c == '\r') return -1;

        if (*c == '\\') {
            ++c;
            switch (*c) {
            case 'b':  bytes[0] = '\b';   break;
            case 't':  bytes[0] = '\t';   break;
            case 'n':  bytes[0] = '\n';   break;
            case 'f':  bytes[0] = '\f';   break;
            case 'r':  bytes[0] = '\r';   break;
            case 'e':  bytes[0] = '\x1b'; break;
            case '"':  bytes[0] = '"';    break;
            case '\\': bytes[0] = '\\';   break;
            case 'u':
            case 'U': {
                int digits = *c == 'u' ? 4 : 8;
                uint32_t code = 0;
                for (int i = 1; i <= digits; ++i) {
                    if (!isxdigit((unsigned char) c[i])) return -1;
                    code = code * 16 + (isdigit((unsigned char) c[i]) ? c[i] - '0' : tolower((unsigned char) c[i]) - 'a' + 10);
                }
                if (code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff)) return -1;
                count = toml_put_utf8(code, bytes);
                c += digits;
            } break;
            default: return -1;
            }
        }

        if (buffer) {
            if (used + count >= size) return -1;
            memcpy(buffer + used, bytes, count);
        }
        used += count;
    }

    if (buffer) buffer[used] = '\0';
    return c - start;
}

static bool toml_fail(struct toml_document *document, int line, const char *error)
{
    document->error = error;
    document->error_line = line;
    return false;
}

static void toml_free(struct toml_document *document)
{
    buf_free(document->items);
    buf_free(document->tables);
    memset(document, 0, sizeof(*document));
}

static bool toml_key_equals(const char *text, struct toml_item *item, const char *key)
{
    return (int) strlen(key) == item->key_length && strncmp(text + item->key_offset, key, item->key_length) == 0;
}

static struct toml_item *toml_find(const char *text, struct toml_document *document, int table, const char *key)
{
    for (int i = 0; i < buf_len(document->items); ++i) {
        struct toml_item *item = &document->items[i];
        if (item->table == table && toml_key_equals(text, item, key)) return item;
    }
    return NULL;
}

//
// NOTE: Writes the name of a table without blanks and quotes. The header can be [ space."2" ], for example.
//

static bool toml_table_name(const char *text, struct toml_table *table, char *buffer, int size)
{
    int used = 0;

    for (int i = 0; i < table->name_length; ++i) {
        char c = text[table->name_offset + i];
        if (c == ' ' || c == '\t' || c == '"' || c == '\'') continue;
        if (used + 1 >= size) return false;
        buffer[used++] = c;
    }

    buffer[used] = '\0';
    return true;
}

static bool toml_table_name_equals(const char *text, struct toml_table *table, const char *name)
{
    char buffer[128];
    return toml_table_name(text, table, buffer, sizeof(buffer)) && string_equals(buffer, name);
}

//
// NOTE: Returns false and sets the error if the text is not correct. Call toml_free in both cases.
//

static bool toml_parse(const char *text, struct toml_document *document)
{
    int table = TOML_ROOT;
    int line = 1;

    memset(document, 0, sizeof(*document));

    for (const char *c = text; *c;) {
        const char *line_start = c;
        c = toml_skip_blanks(c);

        if (*c == '[') {
            struct toml_table entry = { .line = line, .offset = line_start - text, .is_array = c[1] == '[' };
            c += entry.is_array ? 2 : 1;
            c = toml_skip_blanks(c);

            const char *name = c;
            while (*c && *c != '\n' && *c != ']') {
                char quote = (*c == '"' || *c == '\'') ? *c : 0;
                ++c;
                if (!quote) continue;
                while (*c && *c != '\n' && *c != quote) c += (quote == '"' && c[0] == '\\' && c[1] && c[1] != '\n') ? 2 : 1;
                if (*c == quote) ++c;
            }

            const char *name_end = c;
            while (name_end > name && (name_end[-1] == ' ' || name_end[-1] == '\t')) --name_end;
            if (name_end == name) return toml_fail(document, line, "the table has no name");
            if (c[0] != ']' || (entry.is_array && c[1] != ']')) return toml_fail(document, line, "the table name does not end with a bracket");
            c += entry.is_array ? 2 : 1;

            entry.name_offset = name - text;
            entry.name_length = name_end - name;

            // NOTE: A change to the text goes to one table, so a table that is not in an array has one place.
            char table_name[128];
            if (!toml_table_name(text, &entry, table_name, sizeof(table_name))) return toml_fail(document, line, "the table name is too long");
            for (int i = 0; !entry.is_array && i < buf_len(document->tables); ++i) {
                if (!document->tables[i].is_array && toml_table_name_equals(text, &document->tables[i], table_name)) return toml_fail(document, line, "the table is in the file two times");
            }

            buf_push(document->tables, entry);
            table = buf_len(document->tables) - 1;
        } else if (*c && *c != '\n' && *c != '\r' && *c != '#') {
            struct toml_item item = { .table = table, .line = line };

            if (*c == '"' || *c == '\'') {
                char quote = *c++;
                int length = quote == '"' ? toml_read_string(c, NULL, 0) : (int) strcspn(c, "'\n");
                if (length < 0 || c[length] != quote) return toml_fail(document, line, "the key is not correct");
                item.key_offset = c - text;
                item.key_length = length;
                c += length + 1;
            } else {
                item.key_offset = c - text;
                while (toml_is_bare_key_char(*c)) ++c;
                item.key_length = (c - text) - item.key_offset;
                if (!item.key_length) return toml_fail(document, line, "the line does not start with a key");
            }

            c = toml_skip_blanks(c);
            if (*c == '.') return toml_fail(document, line, "keys with dots are not supported");
            if (*c != '=') return toml_fail(document, line, "the key has no equals sign");
            c = toml_skip_blanks(c + 1);

            item.value_offset = c - text;
            if (*c == '"') {
                if (c[1] == '"' && c[2] == '"') return toml_fail(document, line, "strings with more lines are not supported");
                int length = toml_read_string(c + 1, NULL, 0);
                if (length < 0) return toml_fail(document, line, "the string is not correct");
                item.type = TOML_STRING;
                c += length + 2;
            } else if (*c == '\'') {
                if (c[1] == '\'' && c[2] == '\'') return toml_fail(document, line, "strings with more lines are not supported");
                int length = strcspn(c + 1, "'\n");
                if (c[length + 1] != '\'') return toml_fail(document, line, "the string does not end");
                item.type = TOML_LITERAL_STRING;
                c += length + 2;
            } else if (*c == '[') {
                return toml_fail(document, line, "arrays are not supported");
            } else if (*c == '{') {
                return toml_fail(document, line, "inline tables are not supported");
            } else {
                const char *word = c;
                while (!toml_is_value_end(*c)) ++c;
                int length = c - word;

                if (!length) return toml_fail(document, line, "the key has no value");
                if ((length == 4 && strncmp(word, "true", 4) == 0) || (length == 5 && strncmp(word, "false", 5) == 0)) {
                    item.type = TOML_BOOLEAN;
                } else if (!toml_number_type(word, length, &item.type)) {
                    return toml_fail(document, line, "the value is not a string in quotes, a number, true or false");
                }
            }
            item.value_length = (c - text) - item.value_offset;

            char key[128];
            snprintf(key, sizeof(key), "%.*s", item.key_length, text + item.key_offset);
            if (item.key_length < (int) sizeof(key) && toml_find(text, document, table, key)) return toml_fail(document, line, "the key is in the table two times");
            buf_push(document->items, item);
        }

        c = toml_skip_blanks(c);
        if (*c == '#') c += strcspn(c, "\n");
        if (*c == '\r' && c[1] == '\n') ++c;
        if (*c && *c != '\n') return toml_fail(document, line, "there is text after the value");
        if (*c) ++c;
        ++line;
    }

    return true;
}

//
// NOTE: Writes the value as plain text: a string without quotes and a number without separators.
//

static bool toml_value_text(const char *text, struct toml_item *item, char *buffer, int size)
{
    const char *value = text + item->value_offset;
    int used = 0;

    switch (item->type) {
    case TOML_STRING:
        return toml_read_string(value + 1, buffer, size) >= 0;
    case TOML_LITERAL_STRING:
        return snprintf(buffer, size, "%.*s", item->value_length - 2, value + 1) < size;
    case TOML_BOOLEAN:
        return snprintf(buffer, size, "%.*s", item->value_length, value) < size;
    case TOML_INTEGER:
    case TOML_FLOAT:
        for (int i = 0; i < item->value_length; ++i) {
            if (value[i] == '_' || (i == 0 && value[i] == '+')) continue;
            if (used + 1 >= size) return false;
            buffer[used++] = value[i];
        }
        buffer[used] = '\0';
        return true;
    }

    return false;
}

//
// NOTE: Writes a string in double quotes.
//

static bool toml_quote(const char *string, char *buffer, int size)
{
    int used = 0;
    if (size < 3) return false;
    buffer[used++] = '"';

    for (const char *c = string; *c; ++c) {
        char escaped[8];
        unsigned char byte = *c;

        if (byte == '"' || byte == '\\')    snprintf(escaped, sizeof(escaped), "\\%c", byte);
        else if (byte == '\n')              snprintf(escaped, sizeof(escaped), "\\n");
        else if (byte == '\t')              snprintf(escaped, sizeof(escaped), "\\t");
        else if (byte < 0x20 || byte == 0x7f) snprintf(escaped, sizeof(escaped), "\\u%04x", byte);
        else                                snprintf(escaped, sizeof(escaped), "%c", byte);

        int length = strlen(escaped);
        if (used + length + 2 > size) return false;
        memcpy(buffer + used, escaped, length);
        used += length;
    }

    buffer[used++] = '"';
    buffer[used] = '\0';
    return true;
}

//
// NOTE: Functions that change the text. Each one returns a new text and keeps all other text. Free the
// result. The document is the result of toml_parse for the text.
//

#define TOML_NONE (-2)

static int toml_line_start(const char *text, int offset)
{
    while (offset > 0 && text[offset - 1] != '\n') --offset;
    return offset;
}

static int toml_line_end(const char *text, int offset)
{
    offset += strcspn(text + offset, "\n");
    return text[offset] == '\n' ? offset + 1 : offset;
}

//
// NOTE: The comment lines directly before a line are a part of it, for example the comment of a table.
//

static int toml_comment_start(const char *text, int offset)
{
    while (offset > 0) {
        int previous = toml_line_start(text, offset - 1);
        if (*toml_skip_blanks(text + previous) != '#') break;
        offset = previous;
    }
    return offset;
}

static char *toml_replace(const char *text, int offset, int length, const char *replacement)
{
    char *result = NULL;
    if (asprintf(&result, "%.*s%s%s", offset, text, replacement, text + offset + length) < 0) return NULL;
    return result;
}

//
// NOTE: Returns the first table with this name from an index, or TOML_NONE.
//

static int toml_find_table(const char *text, struct toml_document *document, const char *name, bool is_array, int from)
{
    for (int i = from; i < buf_len(document->tables); ++i) {
        if (document->tables[i].is_array == is_array && toml_table_name_equals(text, &document->tables[i], name)) return i;
    }
    return TOML_NONE;
}

//
// NOTE: The value is TOML, for example 10 or "bsp". A new key goes after the last key of its table. In the
// root table that is before the first header, because a key after a header is in that table.
//

static char *toml_set(const char *text, struct toml_document *document, int table, const char *key, const char *value)
{
    char *result = NULL;
    char *line = NULL;

    // NOTE: A key with other characters goes in quotes, for example "app!".
    bool is_bare = true;
    if (!*key) return NULL;
    for (const char *c = key; *c; ++c) {
        if (*c == '"' || *c == '\\' || (unsigned char) *c < 0x20) return NULL;
        if (!toml_is_bare_key_char(*c)) is_bare = false;
    }
    const char *quote = is_bare ? "" : "\"";

    struct toml_item *item = toml_find(text, document, table, key);
    if (item) return toml_replace(text, item->value_offset, item->value_length, value);

    struct toml_item *last = NULL;
    for (int i = 0; i < buf_len(document->items); ++i) {
        if (document->items[i].table == table) last = &document->items[i];
    }

    int offset = strlen(text);
    const char *after = "";

    if (last) {
        offset = toml_line_end(text, last->value_offset + last->value_length);
    } else if (table != TOML_ROOT) {
        offset = toml_line_end(text, document->tables[table].offset);
    } else if (buf_len(document->tables)) {
        offset = toml_comment_start(text, document->tables[0].offset);
        after = "\n";
    }

    const char *before = (offset > 0 && text[offset - 1] != '\n') ? "\n" : "";
    if (asprintf(&line, "%s%s%s%s = %s\n%s", before, quote, key, quote, value, after) < 0) return NULL;
    result = toml_replace(text, offset, 0, line);
    free(line);
    return result;
}

static char *toml_remove_key(const char *text, struct toml_document *document, int table, const char *key)
{
    struct toml_item *item = toml_find(text, document, table, key);
    if (!item) return strdup(text);

    int start = toml_line_start(text, item->key_offset);
    int end = toml_line_end(text, item->value_offset + item->value_length);
    return toml_replace(text, start, end - start, "");
}

//
// NOTE: Removes the header, the keys and the comment of a table. The comment of the next table stays.
//

static char *toml_remove_table(const char *text, struct toml_document *document, int table)
{
    int length = strlen(text);
    int start = toml_comment_start(text, toml_line_start(text, document->tables[table].offset));
    int end = table + 1 < buf_len(document->tables) ? toml_comment_start(text, document->tables[table + 1].offset) : length;

    // NOTE: Do not keep empty lines at the end of the text.
    while (end == length && start > 0) {
        int previous = toml_line_start(text, start - 1);
        const char *c = toml_skip_blanks(text + previous);
        if (*c != '\n' && !(c[0] == '\r' && c[1] == '\n')) break;
        start = previous;
    }
    return toml_replace(text, start, end - start, "");
}

//
// NOTE: Adds the header of a table at the end of the text, after an empty line.
//

static char *toml_append_table(const char *text, const char *name, bool is_array)
{
    char *result = NULL;
    int length = strlen(text);

    const char *before = "\n\n";
    if (length == 0 || (length > 1 && text[length - 1] == '\n' && text[length - 2] == '\n')) before = "";
    else if (text[length - 1] == '\n')                                                      before = "\n";

    if (asprintf(&result, "%s%s%s%s%s\n", text, before, is_array ? "[[" : "[", name, is_array ? "]]" : "]") < 0) return NULL;
    return result;
}

#endif
