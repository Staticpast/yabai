#include "../../src/manifest.m"

#define TEST_SIG(name) bool test_##name(void)
typedef TEST_SIG(function);

#define TEST_FUNC(name, code) static TEST_SIG(name) { char *test_name = #name; bool result = true; {code} return result; }
#define TEST_CHECK(r, e) if ((r) != (e)) { printf("                   \e[1;33m%s\e[m\e[1;31m#%d %s == %s\e[m \e[1;31m(%d == %d)\e[m\n", test_name, __LINE__, #r, #e, r, e); result = false; }

#include "helpers.c"
#include "hashtable.c"
#include "area.c"
#include "backports.c"
#include "native_tabs.c"
#include "mouse_drag.c"
#include "zoom.c"
#include "window_slot.c"
#include "view.c"
#include "open_menus.c"
#include "message.c"
#include "rule.c"
#include "mission_control.c"
#include "service.c"
#include "menu_bar.c"
#include "app_rules.c"
#include "toml.c"
#include "user_file.c"
#include "shell.c"
#include "config_file.c"
#include "settings_document.c"
#include "saved.c"
#include "settings_file.c"
#include "settings.c"
#include "settings_window.c"
#include "updates.c"
#include "centered.c"
#include "shortcuts.c"
#include "unsupported.c"
#include "space_grid.c"
#include "overview.c"
#include "space_gesture.c"

#define TEST_ENTRY(name) { #name, test_##name },
#define TEST_LIST                                              \
    TEST_ENTRY(unsupported_config_command_keeps_the_next_command) \
    TEST_ENTRY(unsupported_rule_key_keeps_the_other_parts_of_the_rule) \
    TEST_ENTRY(unsupported_commands_give_the_reason) \
    TEST_ENTRY(display_area_is_in_direction)                   \
    TEST_ENTRY(closest_display_in_direction)                   \
    TEST_ENTRY(view_find_window_list_large_stack)              \
    TEST_ENTRY(view_find_min_depth_leaf_node_large_tree)       \
    TEST_ENTRY(ax_retry_delay_has_limit)                       \
    TEST_ENTRY(view_swap_node_window_single)                   \
    TEST_ENTRY(view_swap_node_window_stack)                    \
    TEST_ENTRY(view_swap_node_window_insertion_point)          \
    TEST_ENTRY(drag_feedback_node_resets_when_its_window_is_removed) \
    TEST_ENTRY(drag_feedback_node_resets_when_its_content_moves_to_the_parent) \
    TEST_ENTRY(drag_feedback_node_resets_when_it_splits) \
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
    TEST_ENTRY(user_file_new_path_matches_the_search_order) \
    TEST_ENTRY(user_file_write_makes_the_directory_and_keeps_the_link_and_the_mode) \
    TEST_ENTRY(shell_reads_the_words_of_a_line) \
    TEST_ENTRY(shell_finds_the_end_of_a_block) \
    TEST_ENTRY(shell_ends_only_the_inner_block) \
    TEST_ENTRY(shell_line_with_quotes_can_be_independent) \
    TEST_ENTRY(app_rules_pattern_matches_only_the_name) \
    TEST_ENTRY(settings_finds_the_settings_that_a_message_changes) \
    TEST_ENTRY(settings_config_message_changes_its_setting) \
    TEST_ENTRY(config_file_finds_the_value_of_a_simple_option) \
    TEST_ENTRY(config_file_finds_no_value_for_an_option_that_is_not_simple) \
    TEST_ENTRY(config_file_finds_the_options_for_all_spaces) \
    TEST_ENTRY(config_file_finds_the_options_of_one_space) \
    TEST_ENTRY(settings_locks_the_options_of_the_config_file) \
    TEST_ENTRY(settings_window_shows_the_values_of_the_selected_space) \
    TEST_ENTRY(config_file_removes_the_commands_that_the_settings_file_can_have) \
    TEST_ENTRY(config_file_keeps_the_commands_in_a_block) \
    TEST_ENTRY(config_file_removes_only_the_commands_with_a_wanted_option) \
    TEST_ENTRY(config_file_copy_has_the_lines_of_the_file) \
    TEST_ENTRY(config_file_copy_has_the_mode_of_the_file) \
    TEST_ENTRY(config_file_new_text_has_no_config_commands) \
    TEST_ENTRY(config_file_removes_the_commands_for_one_space) \
    TEST_ENTRY(config_file_finds_the_rules_that_the_settings_file_can_have) \
    TEST_ENTRY(config_file_keeps_a_rule_that_depends_on_other_lines) \
    TEST_ENTRY(toml_reads_the_values_of_the_root_table) \
    TEST_ENTRY(toml_keeps_the_tables_apart) \
    TEST_ENTRY(toml_gives_the_line_of_an_error) \
    TEST_ENTRY(toml_changes_a_value_and_keeps_the_other_text) \
    TEST_ENTRY(toml_adds_a_new_key_to_the_root_table) \
    TEST_ENTRY(toml_writes_a_string_that_it_can_read) \
    TEST_ENTRY(toml_finds_a_table_by_its_name) \
    TEST_ENTRY(toml_changes_the_keys_of_a_table) \
    TEST_ENTRY(toml_adds_and_removes_a_table) \
    TEST_ENTRY(settings_document_writes_each_setting_with_its_type) \
    TEST_ENTRY(settings_document_reads_the_values_for_the_config_commands) \
    TEST_ENTRY(settings_document_reads_the_values_that_it_writes) \
    TEST_ENTRY(saved_gives_the_settings_of_an_older_version) \
    TEST_ENTRY(settings_document_applies_only_the_values_that_changed) \
    TEST_ENTRY(settings_file_takes_the_plain_commands_of_the_config_file) \
    TEST_ENTRY(settings_document_example_has_each_setting) \
    TEST_ENTRY(settings_document_reads_the_spaces_the_apps_the_rules_and_the_shortcuts) \
    TEST_ENTRY(settings_document_changes_the_settings_of_one_space) \
    TEST_ENTRY(settings_document_changes_an_app) \
    TEST_ENTRY(settings_document_changes_the_shortcuts) \
    TEST_ENTRY(saved_gives_the_spaces_the_apps_and_the_shortcuts_of_an_older_version) \
    TEST_ENTRY(settings_document_finds_the_parts_that_changed) \
    TEST_ENTRY(settings_file_takes_the_rules_of_the_config_file) \
    TEST_ENTRY(settings_window_turns_the_shortcuts_on_when_the_user_leaves) \
    TEST_ENTRY(settings_converts_numbers_and_values) \
    TEST_ENTRY(settings_applies_the_values_of_the_settings_file) \
    TEST_ENTRY(settings_knows_the_commands_of_the_config_file) \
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
    TEST_ENTRY(shortcuts_suggestions_are_valid_and_different) \
    TEST_ENTRY(shortcuts_have_a_text_for_the_settings_file) \
    TEST_ENTRY(overview_opens_only_for_the_selected_keys) \
    TEST_ENTRY(space_gesture_waits_only_for_a_limited_time) \
    TEST_ENTRY(message_grid_columns_have_limits) \
    TEST_ENTRY(message_overview_modifier_accepts_only_its_values) \
    TEST_ENTRY(message_label_of_a_space_wins_over_the_direction) \
    TEST_ENTRY(overview_grid_fits_on_the_display) \
    TEST_ENTRY(overview_has_a_grid_for_each_display) \
    TEST_ENTRY(overview_finds_the_front_window_at_a_point) \
    TEST_ENTRY(overview_moves_a_window_only_to_another_user_space) \
    TEST_ENTRY(overview_window_keeps_its_place_on_the_display) \
    TEST_ENTRY(space_gesture_has_a_velocity_only_in_the_last_phase) \
    TEST_ENTRY(space_gesture_event_accepts_the_raw_data) \
    TEST_ENTRY(space_grid_moves_to_the_next_space) \
    TEST_ENTRY(space_grid_wraps_inside_the_row_and_the_column) \
    TEST_ENTRY(space_grid_stays_when_there_is_no_other_space) \
    TEST_ENTRY(hashtable_keeps_its_entries_when_it_grows) \
    TEST_ENTRY(view_leafs_are_in_the_same_order_in_both_directions) \
    TEST_ENTRY(view_rotate_turns_the_layout) \
    TEST_ENTRY(view_mirror_changes_one_axis) \
    TEST_ENTRY(view_balance_gives_each_column_the_same_width) \
    TEST_ENTRY(view_equalize_changes_one_axis) \
    TEST_ENTRY(view_gap_is_between_the_windows) \
    TEST_ENTRY(view_splits_the_window_at_the_insertion_point) \
    TEST_ENTRY(view_stack_adds_a_window_after_the_active_window) \
    TEST_ENTRY(view_stack_has_no_window_limit) \
    TEST_ENTRY(open_menu_counts_the_menu_of_yabai) \
    TEST_ENTRY(open_menu_ignores_a_close_without_an_open) \
    TEST_ENTRY(open_menu_goes_away_with_its_application) \
    TEST_ENTRY(open_menus_can_be_cleared) \
    TEST_ENTRY(message_tokens_end_at_the_empty_string) \
    TEST_ENTRY(message_token_has_the_type_of_its_text) \
    TEST_ENTRY(message_key_value_pair_splits_at_the_first_operator) \
    TEST_ENTRY(message_label_is_not_a_number_or_a_selector) \
    TEST_ENTRY(string_escape_gives_valid_json) \
    TEST_ENTRY(rule_needs_a_filter_and_valid_values) \
    TEST_ENTRY(rule_matches_when_all_filters_match) \
    TEST_ENTRY(rule_effects_of_a_later_rule_win) \
    TEST_ENTRY(rules_keep_their_order_when_one_is_removed) \
    TEST_ENTRY(app_rules_stay_before_the_rules_of_the_config_file) \
    TEST_ENTRY(file_rules_stay_between_the_rules_for_apps_and_the_rules_of_the_config_file) \
    TEST_ENTRY(file_rules_do_not_win_over_the_config_file_on_open_windows) \
    TEST_ENTRY(file_rules_know_the_rules_that_follow_the_number_of_a_space) \
    TEST_ENTRY(space_settings_gives_a_space_the_settings_of_its_number) \
    TEST_ENTRY(drop_action_depends_on_the_part_of_the_window)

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
