library am_common;

// ============================================================================
// SHARED ENUMS
// ============================================================================
export 'shared/enums/market_cap_type.dart';
export 'shared/enums/metric_type.dart';
export 'shared/enums/sector_type.dart';
export 'shared/enums/timeframe.dart';
export 'shared/extensions/investment_extensions.dart';
export 'providers/app_timeframe_provider.dart';

// ============================================================================
// ATTACHMENT FEATURE
// ============================================================================
// Data Layer
export 'features/attachment/internal/data/datasources/cloudinary_remote_data_source.dart';
export 'features/attachment/internal/data/repositories/cloudinary_repository_impl.dart';
export 'features/attachment/internal/data/dtos/cloudinary_dto.dart';
export 'features/attachment/internal/data/mappers/cloudinary_mapper.dart';

// ============================================================================
// NOTIFICATION FEATURE
// ============================================================================
export 'features/notifications/domain/notification_entity.dart';
export 'features/notifications/providers/notification_provider.dart';
export 'features/notifications/presentation/notification_bell.dart';

// Domain Layer
export 'features/attachment/internal/domain/repositories/cloudinary_repository.dart';
export 'features/attachment/internal/domain/entities/cloudinary_resource.dart';
export 'features/attachment/internal/domain/usecases/upload_file_usecase.dart';
export 'features/attachment/internal/domain/usecases/upload_batch_files_usecase.dart';


export 'features/attachment/internal/domain/usecases/delete_file_usecase.dart';
export 'features/attachment/internal/domain/usecases/get_resource_usecase.dart';
export 'features/attachment/internal/domain/usecases/list_resources_usecase.dart';

// Presentation Layer
export 'features/attachment/internal/presentation/cubits/attachment_cubit.dart';
export 'features/attachment/internal/presentation/cubits/attachment_state.dart';

// Services
export 'features/attachment/attachment_providers.dart';
export 'features/attachment/internal/services/cloudinary_upload_service.dart';
export 'features/attachment/internal/services/file_upload_service.dart';
export 'core/services/price_service.dart';
export 'core/services/streaming_heartbeat_service.dart';
export 'core/services/streaming_tab_coordinator.dart';
export 'core/models/equity_price_mapper.dart';
export 'core/models/price_update_model.dart';
export 'core/market/market_status.dart';
export 'core/market/market_status_client.dart';
export 'core/market/market_streaming_gate.dart';
export 'core/market/market_streaming_providers.dart';
export 'core/market/market_closed_chip.dart';
export 'core/di/price_providers.dart';
export 'core/feature_flags/feature_flag_keys.dart';
export 'core/feature_flags/feature_flag_config.dart';
export 'core/feature_flags/feature_flag_service.dart';
export 'core/feature_flags/feature_flag_provider.dart';
export 'core/feature_flags/feature_flag_platform.dart';
export 'core/feature_flags/news/news_ui_surface.dart';
export 'core/feature_flags/news/news_feature_flag_keys.dart';
export 'core/feature_flags/news/news_feature_flag_providers.dart';
export 'core/offline_sync/offline_sync.dart';

// Widgets
export 'features/attachment/internal/presentation/widgets/shared_attachment_section.dart';
export 'features/attachment/internal/presentation/widgets/attachment_picker/attachment_picker.dart';
export 'features/attachment/internal/presentation/widgets/attachment_picker/shared/attachment_preview_grid.dart';
export 'features/attachment/internal/presentation/models/pending_attachment.dart';
export 'features/charts/presentation/common_performance_chart.dart';
export 'package:am_design_system/shared/widgets/charts/chart_types.dart';

// Navigation Widgets
export 'features/navigation/widgets/vertical_scroll_navigator.dart';
export 'features/navigation/widgets/horizontal_section_navigator.dart';
export 'features/navigation/widgets/add_trade_fab.dart';
export 'features/navigation/notifications.dart';
export 'features/navigation/global_add_actions_bus.dart';
export 'features/navigation/cross_section_nav_scope.dart';

// ============================================================================
// CORE TECHNICAL INFRASTRUCTURE (From am_library)
// ============================================================================
export 'package:am_library/am_library.dart';

// Remaining local core components
export 'core/config/app_config.dart';
export 'core/config/config_service.dart';
export 'core/navigation/external_navigation.dart';
export 'core/config/demo_login_config.dart';
export 'core/config/env_domains.dart';
export 'core/config/upload_config.dart';
export 'core/config/user_currency_config.dart';
export 'core/session/app_session_state.dart';
export 'core/session/default_portfolio_store.dart';
export 'core/session/favorite_persona_store.dart';
export 'core/session/family_portfolio_filter.dart';
export 'core/session/portfolio_selection_scope.dart';
export 'core/session/session_persistence_service.dart';
export 'core/referral/referral_install_store.dart';
export 'core/avatar/avatar_presets.dart';
export 'core/avatar/user_avatar_preference.dart';
export 'core/avatar/user_avatar_store.dart';
export 'core/avatar/user_avatar.dart';
export 'core/portfolio/portfolio_data_refresh.dart';
export 'core/telemetry/boot_trace.dart';
export 'core/telemetry/boot_rum_collector.dart';
export 'core/di/network_providers.dart';
export 'core/constants/constants.dart';
export 'core/network/websocket/am_websocket_client.dart';
export 'core/network/websocket/websocket_cubit.dart';
export 'core/network/websocket/stomp_connection_cubit.dart';

// ============================================================================
// SHARED
// ============================================================================
// Extensions
// export 'shared/extensions/build_context_extensions.dart';
// export 'shared/extensions/date_time_extensions.dart';
// export 'shared/extensions/num_extensions.dart';
// export 'shared/extensions/string_extensions.dart';
export 'src/widgets/search/am_command_palette.dart';
export 'src/widgets/search/global_search_bridge.dart';
export 'src/widgets/search/chart_search_bridge.dart';
export 'src/widgets/search/journal_search_bridge.dart';
export 'src/widgets/search/orders_search_bridge.dart';
export 'src/widgets/search/mobile_search_scope.dart';
export 'src/widgets/search/mobile_global_search_overlay.dart';
