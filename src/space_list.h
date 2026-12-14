#ifndef SPACE_LIST_H
#define SPACE_LIST_H

//
// NOTE: The spaces of the user, each with the keys "sid", "uuid", "index" and "display". macOS keeps the
// identifier (uuid) of a space when the order of the spaces or the displays changes, so saved data uses it.
//

NSArray *space_list(void);
bool space_list_event_can_change(enum event_type type);
NSDictionary *space_list_find(NSArray *spaces, NSString *uuid);

#endif
