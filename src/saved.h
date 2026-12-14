#ifndef SAVED_H
#define SAVED_H

//
// NOTE: Older versions kept the choices of the user in the preferences of yabai. Now they are in the settings
// file. The settings file takes them at the start and removes them here. Each key has a dictionary:
//
//          Settings:  { <config command>: <value> }
//          Spaces:    { <identifier of the space>: { <config command>: <value> } }
//          Apps:      { <name of the app>: { never_tile: <bool>, space: <identifier of the space> } }
//          Shortcuts: { <name of the command>: { key: <code>, modifiers: <flags> } }
//
// The settings file has the number of a space, and not its identifier. The settings and the apps of a space
// that is not connected stay here until a start with that space. All functions run on the main thread.
//

#define SAVED_SETTINGS  @"Settings"
#define SAVED_SPACES    @"Spaces"
#define SAVED_APPS      @"Apps"
#define SAVED_SHORTCUTS @"Shortcuts"

// NOTE: Returns a document with the choices that the document of the settings file does not have, or nil if the
// preferences have no choices. The dictionary "left" gets the choices for spaces that are not connected.
NSDictionary *saved_parts(NSDictionary *document, NSDictionary **left);

// NOTE: Removes all choices from the preferences, but not the choices that are left.
void saved_keep(NSDictionary *left);

#endif
