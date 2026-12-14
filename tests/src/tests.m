#include "../../src/manifest.m"

#define TEST_SIG(name) bool test_##name(void)
typedef TEST_SIG(function);

#define TEST_FUNC(name, code) static TEST_SIG(name) { char *test_name = #name; bool result = true; {code} return result; }
#define TEST_CHECK(r, e) if ((r) != (e)) { printf("                   \e[1;33m%s\e[m\e[1;31m#%d %s == %s\e[m \e[1;31m(%d == %d)\e[m\n", test_name, __LINE__, #r, #e, r, e); result = false; }

#include "helpers.c"
#include "area.c"
#include "backports.c"
#include "native_tabs.c"
#include "mouse_drag.c"
#include "zoom.c"
#include "window_slot.c"
#include "mission_control.c"
#include "service.c"
#include "menu_bar.c"
#include "app_rules.c"
#include "config_file.c"
#include "settings.c"
#include "settings_window.c"
#include "updates.c"
#include "centered.c"
#include "shortcuts.c"
#include "unsupported.c"

#define TEST_ENTRY(name) { #name, test_##name },
#define TEST_LIST                                              \
    TEST_ENTRY(unsupported_config_command_keeps_the_next_command) \
    TEST_ENTRY(unsupported_rule_key_keeps_the_other_parts_of_the_rule) \
    TEST_ENTRY(unsupported_commands_give_the_reason) \
    TEST_ENTRY(display_area_is_in_direction)                   \
    TEST_ENTRY(closest_display_in_direction)                   \
    TEST_ENTRY(view_find_window_list_full_stack)               \
    TEST_ENTRY(view_find_min_depth_leaf_node_large_tree)       \
    TEST_ENTRY(process_recovery_delay_has_limit)               \
    TEST_ENTRY(view_swap_node_window_single)                   \
    TEST_ENTRY(view_swap_node_window_stack)                    \
    TEST_ENTRY(view_swap_node_window_insertion_point)          \
    TEST_ENTRY(drag_feedback_node_resets_when_its_window_is_removed) \
    TEST_ENTRY(drag_feedback_node_resets_when_its_content_moves_to_the_parent) \
    TEST_ENTRY(fullscreen_zoom_stays_when_a_child_of_the_root_splits) \
    TEST_ENTRY(fullscreen_zoom_stays_when_a_deeper_node_splits) \
    TEST_ENTRY(parent_zoom_moves_to_the_new_parent_when_a_deeper_node_splits) \
    TEST_ENTRY(window_slot_restores_the_layout_for_each_window) \
    TEST_ENTRY(window_slot_restores_the_place_after_the_neighbours_change) \
    TEST_ENTRY(window_slot_keeps_the_other_windows_when_a_neighbour_moves_away) \
    TEST_ENTRY(window_slot_is_not_used_when_the_neighbours_are_gone_or_the_view_differs) \
    TEST_ENTRY(window_slot_restores_a_stack) \
    TEST_ENTRY(window_slot_keeps_the_zoom_of_the_other_windows) \
    TEST_ENTRY(mission_control_mode_needs_the_overlay) \
    TEST_ENTRY(mission_control_mode_ignores_other_windows) \
    TEST_ENTRY(service_path_follows_a_link_into_an_app)        \
    TEST_ENTRY(service_path_keeps_a_link_to_a_plain_binary) \
    TEST_ENTRY(service_job_name_tells_the_service_from_the_app) \
    TEST_ENTRY(menu_bar_kind_uses_fullscreen_before_the_layout) \
    TEST_ENTRY(menu_bar_space_falls_back_to_the_active_display) \
    TEST_ENTRY(config_file_new_path_matches_the_search_order) \
    TEST_ENTRY(app_rules_pattern_matches_only_the_name) \
    TEST_ENTRY(settings_finds_the_settings_that_a_message_changes) \
    TEST_ENTRY(settings_config_message_changes_its_setting) \
    TEST_ENTRY(config_file_changes_simple_options) \
    TEST_ENTRY(config_file_does_not_change_complex_options) \
    TEST_ENTRY(config_file_finds_options_that_the_window_cannot_change) \
    TEST_ENTRY(config_file_finds_the_options_of_one_space) \
    TEST_ENTRY(settings_control_uses_the_file_and_the_start) \
    TEST_ENTRY(settings_window_puts_the_values_for_all_spaces_in_a_new_file) \
    TEST_ENTRY(settings_window_turns_the_shortcuts_on_when_the_user_leaves) \
    TEST_ENTRY(app_rules_stay_before_the_rules_of_the_config_file) \
    TEST_ENTRY(settings_converts_numbers_and_values) \
    TEST_ENTRY(updates_compares_versions_as_numbers) \
    TEST_ENTRY(centered_width_grows_with_the_columns) \
    TEST_ENTRY(centered_layout_counts_the_columns_side_by_side) \
    TEST_ENTRY(centered_layout_adds_a_column_while_it_has_space) \
    TEST_ENTRY(centered_layout_needs_a_wide_display) \
    TEST_ENTRY(centered_layout_has_space_on_all_sides) \
    TEST_ENTRY(centered_layout_has_equal_columns) \
    TEST_ENTRY(centered_column_width_can_change_by_a_step) \
    TEST_ENTRY(shortcuts_have_one_command) \
    TEST_ENTRY(shortcuts_need_a_modifier) \
    TEST_ENTRY(shortcuts_suggestions_are_valid_and_different)

static struct {
    char *name;
    test_function *func;
} tests[] = {
    TEST_LIST
};

int main(int argc, char **argv)
{
    if (!ts_init(MEGABYTES(1))) return EXIT_FAILURE;

    int succeeded = 0;
    int failed = 0;
    int total = array_count(tests);
    printf("\e[1;34m -- Running %d tests\e[m\n\n", total);

    uint64_t cpu_freq  = read_cpu_freq();
    uint64_t begin_tsc = read_cpu_timer();

    for (int i = 0; i < total; ++i) {
        uint64_t tsc = read_cpu_timer();
        bool result = tests[i].func();
        double ms_elapsed = 1000.0 * (double)(read_cpu_timer() - tsc) / (double)cpu_freq;

        printf("(%0.4fms) %s \e[1;33m%s\e[m\n", ms_elapsed, result ? "\e[1;32msuccess\e[m" : " \e[1;31mfailed\e[m", tests[i].name);
        if (result) ++succeeded; else ++failed;
    }

    double ms_elapsed = 1000.0 * (double)(read_cpu_timer() - begin_tsc) / (double)cpu_freq;
    printf("\n\e[1;34m -- Completed (%0.4fms)\e[m\n", ms_elapsed);
    printf("\t%d \e[1;32msucceeded\e[m\n", succeeded);
    printf("\t%d \e[1;31mfailed\e[m\n", failed);
    printf("\t%d \e[1;33mtotal\e[m\n", total);

    return total == succeeded ? EXIT_SUCCESS : EXIT_FAILURE;
}
