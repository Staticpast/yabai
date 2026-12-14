#ifndef SPACE_LIST_H
#define SPACE_LIST_H

//
// NOTE: The spaces of the user, each with the keys "sid", "uuid", "index" and "display". The index is the
// place of the space in Mission Control, and the settings file uses it. macOS keeps the identifier (uuid)
// of a space when the order of the spaces or the displays changes. The index changes.
//

NSArray *space_list(void);
bool space_list_event_can_change(enum event_type type);
NSDictionary *space_list_find(NSArray *spaces, NSString *uuid);
NSDictionary *space_list_at(NSArray *spaces, int index);

#endif
