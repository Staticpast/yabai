//
// NOTE: The spaces of the user in the order of Mission Control.
//

NSArray *space_list(void)
{
    NSMutableArray *result = [NSMutableArray array];
    NSArray *displays = [(NSArray *) SLSCopyManagedDisplaySpaces(g_connection) autorelease];
    int index = 0;
    int display_index = 0;

    for (NSDictionary *display in displays) {
        ++display_index;

        for (NSDictionary *space in display[@"Spaces"]) {
            ++index;
            if ([space[@"type"] intValue] != 0 || !space[@"id64"]) continue;

            // NOTE: The identifier of the first space can be empty.
            NSString *uuid = space[@"uuid"];
            [result addObject:@{ @"sid":     space[@"id64"],
                                 @"uuid":    [uuid length] ? uuid : @"first",
                                 @"index":   @(index),
                                 @"display": @(display_index) }];
        }
    }

    return result;
}

NSDictionary *space_list_find(NSArray *spaces, NSString *uuid)
{
    for (NSDictionary *space in spaces) {
        if ([space[@"uuid"] isEqual:uuid]) return space;
    }
    return nil;
}

NSDictionary *space_list_at(NSArray *spaces, int index)
{
    for (NSDictionary *space in spaces) {
        if ([space[@"index"] intValue] == index) return space;
    }
    return nil;
}

//
// NOTE: The user changes the order of the spaces in Mission Control.
//

bool space_list_event_can_change(enum event_type type)
{
    return type == SLS_SPACE_CREATED || type == SLS_SPACE_DESTROYED || type == DISPLAY_ADDED || type == DISPLAY_REMOVED || type == MISSION_CONTROL_CHECK;
}
