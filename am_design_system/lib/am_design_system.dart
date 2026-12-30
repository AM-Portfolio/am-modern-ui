library am_design_system;

// ============================================================================
// CORE LAYER - Foundation
// ============================================================================

// Theme
export 'core/theme/app_theme.dart';
export 'core/theme/am_chart_theme.dart';
export 'core/theme/app_colors.dart';
export 'core/theme/app_colors_theme.dart';
export 'core/theme/intelligence_colors.dart';
export 'core/theme/ipo_colors.dart';
export 'core/theme/app_spacing.dart';
export 'core/theme/app_radii.dart';
export 'core/theme/app_type_scale.dart';
export 'core/theme/app_text_styles.dart';
export 'core/theme/app_component_sizes.dart';
export 'core/theme/color_extensions.dart';
export 'core/theme/app_typography.dart';
export 'core/theme/app_animations.dart';
export 'core/theme/app_glassmorphism.dart';
export 'core/theme/app_glassmorphism_v2.dart';
export 'core/theme/web_glass.dart';
export 'core/theme/cubit/theme_cubit.dart';
export 'core/theme/theme_repository.dart';
export 'core/config/design_system_config.dart';
export 'core/config/design_system_provider.dart';
export 'core/config/brand_config.dart';
export 'core/config/feature_flags.dart';

// Contracts
export 'core/contracts/design_contract.dart';

// Utils
export 'core/utils/common_logger.dart';
export 'core/utils/device_utils.dart';
export 'core/utils/string_utils.dart';
export 'core/utils/validators.dart';
export 'core/utils/conditional_mouse_region.dart';
export 'core/utils/browser_zoom.dart';
export 'core/utils/browser_zoom_platform.dart';
export 'shared/widgets/zoom/browser_zoom_host.dart';
export 'shared/widgets/zoom/app_zoom_scroll_guard.dart';
export 'shared/widgets/account/am_user_account_view.dart';
export 'shared/widgets/account/developer_connect_section.dart';

// Constants & API Endpoints
export 'core/constants/app_constants.dart';
export 'core/constants/app_config.dart';
export 'core/constants/ui_constants.dart';
export 'core/constants/breakpoints.dart';

// Cache
export 'core/cache/cache_service.dart';
export 'core/cache/cache_keys.dart';
export 'core/cache/cache_provider.dart';

// Navigation Logic
export 'core/navigation/swipe_navigation_controller.dart';
export 'core/navigation/app_web_navigation.dart';

// Module System
export 'core/module/i_module.dart';
export 'core/module/module_config.dart';
export 'core/module/module_type.dart';
export 'core/module/module_context.dart';
export 'core/module/module_color_provider.dart';

// ============================================================================
// SHARED LAYER - Reusable Foundation & Feature Support Components
// ============================================================================

// --- Navigation ---
export 'shared/widgets/navigation/global_sidebar.dart';
export 'shared/widgets/navigation/global_bottom_navigation.dart';
export 'shared/widgets/navigation/global_bottom_nav_visibility.dart';
export 'shared/widgets/navigation/navigation_chrome.dart';
export 'shared/widgets/share/share_link_button.dart';
export 'shared/widgets/navigation/module_bottom_navigation.dart';
export 'shared/widgets/navigation/secondary_sidebar.dart';
export 'shared/widgets/navigation/sidebar_item.dart';
export 'shared/widgets/navigation/sidebar_layout_metrics.dart';
export 'shared/widgets/navigation/sidebar_nav_item.dart';
export 'shared/widgets/navigation/sidebar_primary_action.dart';
export 'shared/widgets/navigation/sidebar_floating_action_menu.dart';
export 'shared/widgets/navigation/floating_menu_action.dart';
export 'shared/widgets/navigation/global_add_menu_actions.dart';
export 'shared/widgets/navigation/am_navigation_trail.dart';
export 'shared/widgets/navigation/quick_actions_sheet.dart';
export 'shared/widgets/navigation/sync_quick_actions_control.dart';
export 'shared/widgets/navigation/swipeable_page_view.dart';
export 'shared/widgets/navigation/sidebar_selector.dart';
export 'shared/widgets/scaffold/unified_sidebar_scaffold.dart';
export 'shared/widgets/scaffold/scoped_content_overlay.dart';

// --- Layouts ---
export 'shared/widgets/layouts/am_adaptive_layout.dart';
export 'shared/widgets/layouts/web_layout.dart';
export 'shared/widgets/layouts/mobile_layout.dart';
export 'shared/widgets/containers/module_container.dart';
export 'shared/widgets/containers/selector_container.dart';
export 'shared/widgets/platform_widget.dart';

// --- Inputs & Controls ---
export 'shared/widgets/buttons/am_back_button.dart';
export 'shared/widgets/buttons/am_trade_action_button.dart';
export 'shared/widgets/buttons/app_button.dart';
export 'shared/widgets/buttons/glossy_button.dart';
export 'shared/widgets/buttons/reset_button.dart';
export 'shared/widgets/inputs/app_text_field.dart';
export 'shared/widgets/inputs/am_numeric_stepper.dart';
export 'shared/widgets/inputs/glass_text_field.dart';
export 'shared/widgets/inputs/app_segmented_control.dart';
export 'shared/widgets/inputs/custom_dropdown.dart';
export 'shared/widgets/inputs/multi_select_dropdown.dart';
export 'shared/widgets/inputs/dropdown_styles.dart';
export 'shared/widgets/inputs/compact_date_range_picker.dart';
export 'shared/widgets/inputs/am_date_range_bottom_sheet.dart';
export 'shared/widgets/inputs/am_toggle_chip.dart';
export 'shared/widgets/inputs/custom_rolling_switch.dart';
export 'shared/widgets/inputs/custom_slide_to_act.dart';
export 'shared/widgets/inputs/theme_mode_picker_dialog.dart';
export 'shared/widgets/inputs/theme_selector.dart';

// --- Display & Cards ---
export 'shared/widgets/am_click_capsule.dart';
export 'shared/widgets/display/pill_selector.dart';
export 'shared/widgets/display/glass_card.dart';
export 'shared/widgets/display/architecture_card.dart';
export 'shared/widgets/cards/app_card.dart';
export 'shared/widgets/cards/investment_card.dart';
export 'shared/widgets/cards/am_stat_card.dart';
export 'shared/widgets/cards/am_mobile_list_tile.dart';
export 'shared/widgets/cards/am_entity_mobile_card.dart';
export 'shared/widgets/portfolio_display_controller.dart';
export 'shared/widgets/display/interactive_background.dart';
// Heatmaps
export 'core/app_logic/domain/entities/heatmap/heatmap_entities.dart';
export 'shared/models/heatmap.dart';
export 'shared/widgets/heatmap/universal_heatmap.dart';
export 'shared/widgets/heatmap/heatmap_config.dart';
export 'shared/widgets/heatmap/core/heatmap_selector_core.dart';
export 'shared/widgets/heatmap/configs/display_config.dart';
export 'shared/widgets/heatmap/configs/interaction_config.dart';
export 'shared/widgets/heatmap/configs/layout_config.dart';
export 'shared/widgets/heatmap/configs/selector_config.dart';
export 'shared/widgets/heatmap/configs/visual_config.dart';
export 'shared/widgets/heatmap/loaders/heatmap_skeleton_loader.dart';
export 'shared/widgets/heatmap/heatmap_interaction_scope.dart';
export 'shared/widgets/heatmap/heatmap_tile_inspector.dart';
export 'shared/widgets/heatmap/templates/mobile_heatmap_defaults.dart';
export 'shared/widgets/heatmap/templates/web_heatmap_defaults.dart';

// Calendar
export 'shared/widgets/calendar/year_calendar/year_calendar.dart';
export 'shared/widgets/calendar/year_calendar/year_calendar_widget.dart';
export 'shared/widgets/calendar/universal_calendar/universal_calendar_widget.dart';
export 'shared/widgets/calendar/universal_calendar/calendar_types.dart';
export 'shared/widgets/calendar/universal_calendar/types.dart';
export 'shared/widgets/calendar/universal_calendar/card_types.dart';
export 'shared/widgets/calendar/universal_calendar/data_provider.dart';

// Tables & Charts
export 'shared/widgets/charts/am_sparkline_chart.dart';
export 'shared/widgets/charts/am_ranked_market_overview.dart';
export 'shared/widgets/charts/am_donut_sparkline.dart';
export 'shared/widgets/charts/am_bar_sparkline.dart';
export 'shared/widgets/tables/sortable_table.dart';
export 'shared/widgets/tables/paginated_sortable_table.dart';
export 'shared/widgets/tables/am_pagination_bar.dart';
export 'shared/widgets/tables/adaptive_data_table.dart';
export 'shared/widgets/tables/am_adaptive_table_view.dart';
export 'shared/widgets/filters/am_filter_pills_bar.dart';
export 'shared/widgets/charts/chart_factory.dart';
export 'shared/widgets/charts/chart_types.dart';
export 'shared/widgets/charts/chart_axis_scale.dart';
export 'shared/widgets/charts/multi_series_chart_data.dart';
export 'shared/widgets/charts/multi_series_chart_config.dart';
export 'shared/widgets/charts/chart_series_legend_chip.dart';
export 'shared/widgets/charts/comparison_chart_colors.dart';
export 'shared/widgets/charts/comparison_chart_view.dart';
export 'shared/widgets/charts/comparison_toolbar_control.dart';
export 'shared/widgets/charts/chart_series_window.dart';
export 'shared/widgets/charts/candle_chart.dart';
export 'shared/widgets/charts/indicators/chart_indicators.dart';
export 'shared/widgets/charts/indicators/indicator_candle_chart.dart';

// Portfolio Charts & Models
export 'shared/widgets/portfolio_overview/models/portfolio_overview_data.dart';
export 'shared/widgets/portfolio_overview/charts/sector_allocation/animated_sector_donut_chart.dart';
export 'shared/widgets/portfolio_overview/charts/market_cap_allocation/animated_market_cap_chart.dart';

// --- Selectors ---
export 'shared/widgets/selectors/selectors.dart';
export 'shared/widgets/selectors/shared_portfolio_selector.dart';
export 'shared/widgets/selectors/shared_family_filter_dropdown.dart';
export 'shared/widgets/selectors/family_aware_portfolio_picker.dart';

// --- Feedback & Loading ---
export 'shared/widgets/empty_state/bull_bear_chess_painter.dart';
export 'shared/widgets/empty_state/paper_trading_empty_state.dart';
export 'shared/widgets/feedback/shimmer_loading.dart';
export 'shared/widgets/feedback/error_widget.dart';
export 'shared/widgets/feedback/animated_page_transition.dart';
export 'shared/widgets/feedback/am_submarine_reveal.dart';
export 'shared/widgets/feedback/animated_list_item.dart';
export 'shared/widgets/feedback/am_session_status_view.dart';
export 'shared/widgets/feedback/demo_account_badge.dart';
export 'shared/widgets/feedback/demo_account_inline_banner.dart';
export 'shared/widgets/feedback/demo_portfolio_banner.dart';
export 'shared/widgets/feedback/am_value_meter.dart';
export 'shared/widgets/feedback/am_top_notification_banner.dart';

// --- Filters ---
export 'shared/widgets/filters/am_filter_panel.dart';
export 'shared/widgets/filters/intelligence_mode_chip.dart';
export 'shared/widgets/feedback/animated_login_elements.dart';

// --- Global Models ---
export 'shared/models/user.dart';
export 'shared/models/holding.dart';
export 'shared/models/am_mover_item.dart'; // Generic mover tile data model
export 'shared/models/am_ranked_market_item.dart';
export 'shared/widgets/holdings/universal_holdings.dart';
export 'shared/widgets/holdings/advanced/advanced_holding_row.dart';
export 'shared/widgets/holdings/advanced/advanced_holdings_template.dart';
export 'shared/widgets/accounts/advanced/advanced_account_row.dart';
export 'shared/widgets/accounts/advanced/advanced_accounts_cards.dart';
export 'shared/widgets/accounts/advanced/advanced_accounts_template.dart';

// export 'shared/models/file_upload_models.dart';\n// export 'models/investment_card/investment_data.dart'; // Missing model

// --- Movers Panel ---
// Shared glassmorphic Top Movers panel â€” use AmTopMoversPanel + AmMoverItem
// in any module. Map your domain model to AmMoverItem, pass the lists, done.
// See am_top_movers_panel.dart for full API docs and usage examples.
export 'shared/widgets/movers/am_top_movers_panel.dart';

// --- Search & Autocomplete ---
export 'shared/widgets/search/smart_search_anchor.dart';
export 'shared/widgets/search/typewriter_hint_controller.dart';

// --- Dialogs ---
export 'shared/widgets/dialogs/confirmation_dialog.dart';
export 'shared/widgets/dialogs/information_dialog.dart';
export 'shared/widgets/dialogs/page_size_dialog.dart';
