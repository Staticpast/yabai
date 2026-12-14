//
// NOTE: A button that records a shortcut. Escape stops, and Delete removes the shortcut.
//

@interface ShortcutButton : NSButton
{
@public
    int index;
    bool is_recording;
    id owner;
}
- (void)showShortcut;
- (void)setRecording:(bool)recording;
@end

@implementation ShortcutButton
- (BOOL)acceptsFirstResponder { return YES; }

- (void)showShortcut
{
    struct shortcut shortcut;
    bool has_shortcut = shortcuts_get(index, &shortcut);

    [self setTitle:is_recording ? @"Press keys…" : has_shortcut ? shortcuts_description(&shortcut) : @"None"];
    [self setContentTintColor:is_recording ? [NSColor controlAccentColor] : has_shortcut ? nil : [NSColor tertiaryLabelColor]];
}

- (void)setRecording:(bool)recording
{
    if (is_recording == recording) return;
    is_recording = recording;
    shortcuts_pause(recording);
    [self showShortcut];
}

- (void)toggleRecording:(id)sender
{
    (void) sender;
    bool recording = !is_recording;
    [[self window] makeFirstResponder:recording ? self : nil];
    [self setRecording:recording];
}

- (BOOL)resignFirstResponder
{
    [self setRecording:false];
    return [super resignFirstResponder];
}

- (void)viewWillMoveToWindow:(NSWindow *)new_window
{
    if (!new_window) [self setRecording:false];
    [super viewWillMoveToWindow:new_window];
}

- (void)record:(NSEvent *)event
{
    struct shortcut shortcut = { .key = [event keyCode], .modifiers = [event modifierFlags] & SHORTCUTS_MOD_MASK };

    if (!shortcut.modifiers && shortcut.key == kVK_Escape) {
        [[self window] makeFirstResponder:nil];
    } else if (!shortcut.modifiers && (shortcut.key == kVK_Delete || shortcut.key == kVK_ForwardDelete)) {
        shortcuts_set(index, NULL);
        [[self window] makeFirstResponder:nil];
    } else if (shortcuts_is_valid(&shortcut)) {
        shortcuts_set(index, &shortcut);
        [[self window] makeFirstResponder:nil];
        [owner performSelector:@selector(showShortcuts)];
    } else {
        NSBeep();
    }
}

- (void)keyDown:(NSEvent *)event
{
    if (is_recording) {
        [self record:event];
    } else {
        [super keyDown:event];
    }
}

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
    if (!is_recording) return [super performKeyEquivalent:event];
    [self record:event];
    return YES;
}
@end
