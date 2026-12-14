#ifndef SETTINGS_DOCUMENT_H
#define SETTINGS_DOCUMENT_H

//
// NOTE: The content of the settings file. The text has the choices of the user:
//
//          layout = "bsp"                  A setting for all spaces. The key is the name of a config command.
//          window_gap = 10
//
//          [space.2]                       The settings of one space. The number is the place in Mission Control.
//          layout = "float"
//
//          [[app]]                         An app of the Apps tab. The name is the full name of the app.
//          name = "Calculator"
//          tile = false
//          space = 2
//
//          [[rule]]                        A rule. The keys are the keys of the rule command.
//          app = "^(Bitwarden|NordVPN)$"
//          manage = false
//
//          [shortcuts]                     The key is the name of a command of the Shortcuts tab.
//          focus_left = "ctrl-alt-left"
//
// A document is a dictionary with the content of the file:
//
//          settings:  { <setting>: <value> }
//          spaces:    { <number of the space>: { <setting>: <value> } }
//          apps:      { <name of the app>: { never_tile: <bool>, space: <number of the space> } }
//          rules:     [ [ "<key>=<value>" ] ]
//          shortcuts: { <name of the command>: <text> }
//
// A setting is its number in "enum setting", and a value is the text for its config command.
//
// The functions have no state and do not use a file. The functions that return a text keep all other text, and
// return nil if the text has an error.
//

#define SETTINGS_DOCUMENT_SETTINGS      @"settings"
#define SETTINGS_DOCUMENT_SPACES        @"spaces"
#define SETTINGS_DOCUMENT_APPS          @"apps"
#define SETTINGS_DOCUMENT_RULES         @"rules"
#define SETTINGS_DOCUMENT_SHORTCUTS     @"shortcuts"

// NOTE: Only in the changes of a document: the values of the spaces that are new.
#define SETTINGS_DOCUMENT_SPACE_CHANGES @"space_changes"

// NOTE: The text of a new file.
NSString *settings_document_new_text(void);

// NOTE: Returns the document of the text, or nil and an error. The list gets a message for each part that yabai does not use.
NSDictionary *settings_document_of(const char *text, NSString **error, NSMutableArray *problems);
NSDictionary *settings_document_with(NSDictionary *document, NSDictionary *parts);
NSDictionary *settings_document_changes(NSDictionary *old_document, NSDictionary *new_document);

NSString *settings_document_text_with_values(NSString *text, NSDictionary *values);
NSString *settings_document_text_with_space_values(NSString *text, int space, NSDictionary *values);
NSString *settings_document_text_without_space(NSString *text, int space);
NSString *settings_document_text_with_app(NSString *text, NSString *app, NSDictionary *entry);
NSString *settings_document_text_with_shortcuts(NSString *text, NSDictionary *texts);
NSString *settings_document_text_with_rules(NSString *text, NSArray *rules);
NSString *settings_document_text_with_parts(NSString *text, NSDictionary *parts);

#endif
