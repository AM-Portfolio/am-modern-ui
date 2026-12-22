import 'dart:convert';

import 'package:am_design_system/am_design_system.dart';
import 'package:am_common/am_common.dart';

import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'package:am_design_system/core/config/feature_flags.dart';
import 'package:am_design_system/core/errors/exceptions.dart';
import 'package:am_design_system/core/errors/failures.dart';
import 'package:am_auth_ui/core/services/secure_storage_service.dart';
import '../../domain/entities/auth_result_entity.dart';
import '../../domain/entities/auth_tokens_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_data_source.dart';
import '../datasources/auth_remote_datasource.dart';
import '../datasources/identity_auth_remote_datasource.dart';
import '../datasources/mock_auth_datasource.dart';
import '../models/auth_result_model.dart';
import '../models/auth_tokens_model.dart';
import '../models/user_model.dart';
import '../services/google_signin_service.dart';

/// Implementation of authentication repository
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(
    this._mockDataSource,
    this._remoteDataSource,
    this._identityDataSource,
    this._storageService,
    this._googleSignInService,
  );
  final MockAuthDataSource _mockDataSource;
  final AuthRemoteDataSource _remoteDataSource;
  final IdentityAuthRemoteDataSource _identityDataSource;
  final SecureStorageService _storageService;
  final GoogleSignInService _googleSignInService;
  final FeatureFlags _featureFlags = FeatureFlags();

  @override
  Future<Either<Failure, AuthResultEntity>> appleLogin() async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.iOS ||
        !_featureFlags.useRealBackendAPI) {
      return const Left(
          AuthFailure('Apple sign-in is available in the iOS app'));
    }
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final token = credential.identityToken;
      if (token == null || token.isEmpty) {
        return const Left(
            AuthFailure('Apple did not return an identity token'));
      }
      final result = await _identityDataSource.appleLogin(
        token,
        givenName: credential.givenName,
        familyName: credential.familyName,
      );
      return await _persistAuthResult(result);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        return const Left(AuthFailure('Apple sign-in was cancelled'));
      }
      return const Left(AuthFailure('Apple sign-in failed'));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (_) {
      return const Left(AuthFailure('Apple sign-in failed'));
    }
  }

  /// Get the appropriate data source based on feature flags
  AuthDataSource get _dataSource {
    if (!_featureFlags.useRealBackendAPI) {
      return _mockDataSource;
    }
    if (_featureFlags.useIdentityAuth) {
      return _identityDataSource;
    }
    return _remoteDataSource;
  }

  @override
  Future<Either<Failure, AuthResultEntity>> register({
    required String name,
    required String email,
    required String password,
    String? phone,
  }) async {
    try {
      final attribution =
          await ReferralInstallStore.instance.signupAttribution();
      final result = await _dataSource.register(
        name: name,
        email: email,
        password: password,
        phone: phone,
        referralCode: attribution.referralCode,
        deviceId: attribution.deviceId,
      );

      // Save tokens to secure storage
      await _storageService.saveAccessToken(result.tokens.accessToken);
      if (result.tokens.refreshToken != null) {
        await _storageService.saveRefreshToken(result.tokens.refreshToken!);
      }
      await _storageService.saveUserId(result.user.id);
      await _storageService.saveUserEmail(result.user.email);
      if (result.user.displayName != null) {
        await _storageService.saveUserDisplayName(result.user.displayName!);
      }
      await _storageService.saveTokenExpiry(result.tokens.expiresAt);
      await ReferralInstallStore.instance.clearPendingReferralCode();

      return Right(_enrichedEntity(result.toEntity()));
    } on AuthException catch (e) {
      return Left(AuthFailure(e.message, code: e.code));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      // Identity register returns 201 + verify message (no tokens) — still clear ref.
      if (e.statusCode == 201) {
        await ReferralInstallStore.instance.clearPendingReferralCode();
      }
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResultEntity>> emailLogin({
    required String email,
    required String password,
  }) async {
    return _login(() => _dataSource.emailLogin(email, password));
  }

  Future<Either<Failure, AuthResultEntity>> _login(
    Future<AuthResultModel> Function() loginCall,
  ) async {
    try {
      final result = await loginCall();
      return await _persistAuthResult(result);
    } on AuthException catch (e) {
      return Left(AuthFailure(e.message, code: e.code));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  Future<Either<Failure, AuthResultEntity>> _persistAuthResult(
    AuthResultModel result,
  ) async {
    final entity = result.toEntity();

    // Save tokens to persistent storage
    await _storageService.saveAccessToken(entity.tokens.accessToken);
    if (entity.tokens.refreshToken != null) {
      await _storageService.saveRefreshToken(entity.tokens.refreshToken!);
    }
    await _storageService.saveUserId(entity.user.id);
    await _storageService.saveUserEmail(entity.user.email);
    if (entity.user.displayName != null) {
      await _storageService.saveUserDisplayName(entity.user.displayName!);
    }
    if (entity.user.photoUrl != null && entity.user.photoUrl!.isNotEmpty) {
      await _storageService.saveUserPhotoUrl(entity.user.photoUrl!);
    }
    await _storageService.saveTokenExpiry(entity.tokens.expiresAt);

    final enriched = _enrichedEntity(entity);

    // Populate in-memory UserContext so all modules are immediately cache-hot
    UserContext.instance.populate(
      accessToken: enriched.tokens.accessToken,
      userId: enriched.user.id,
      email: enriched.user.email,
    );

    return Right(enriched);
  }

  @override
  Future<Either<Failure, AuthResultEntity>> googleLogin() async {
    try {
      CommonLogger.info(
          '🟢 [GOOGLE OAUTH] Step 1: Starting Google Sign-In flow');

      // Step 1: Get Google account and authentication
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Step 2: Calling GoogleSignInService...',
      );
      final googleAccount = await _googleSignInService.signIn();

      if (googleAccount == null) {
        CommonLogger.error(
          '🔴 [GOOGLE OAUTH] ERROR: Google Sign-In cancelled by user',
        );
        return const Left(AuthFailure('Google Sign-In was cancelled'));
      }

      CommonLogger.info('🟢 [GOOGLE OAUTH] Step 3: Google account received');

      // Step 2: Get authentication details to extract ID token
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Step 4: Extracting ID token from Google auth...',
      );
      final googleAuth = await googleAccount.authentication;
      final idToken = googleAuth.idToken;

      if (idToken == null) {
        CommonLogger.error('🔴 [GOOGLE OAUTH] ERROR: ID token is null');
        return const Left(AuthFailure('Failed to get Google ID token'));
      }

      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Step 5: ID token obtained (length: ${idToken.length})',
      );

      // Step 3: Exchange ID token with backend for JWT
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Step 6: Sending ID token to backend...',
      );
      CommonLogger.debug(
        '🟢 [GOOGLE OAUTH] Backend URL: ${_dataSource.runtimeType}',
      );

      final attribution =
          await ReferralInstallStore.instance.signupAttribution();
      var result = await _dataSource.googleLogin(
        idToken,
        referralCode: attribution.referralCode,
        deviceId: attribution.deviceId,
      );

      // Some backend auth paths do not echo Google's `picture` field. Keep
      // the provider photo from the signed ID token in that case.
      final picture = result.user.photoUrl ?? _pictureFromIdToken(idToken);
      final resultWithPhoto = picture == result.user.photoUrl
          ? result
          : AuthResultModel(
              user: UserModel(
                id: result.user.id,
                email: result.user.email,
                displayName: result.user.displayName,
                photoUrl: picture,
                authMethod: result.user.authMethod,
                isDemo: result.user.isDemo,
              ),
              tokens: result.tokens,
            );
      result = resultWithPhoto;

      CommonLogger.info('🟢 [GOOGLE OAUTH] Step 7: Backend response received!');
      CommonLogger.info('🟢 [GOOGLE OAUTH] User ID: ${result.user.id}');
      CommonLogger.info('🟢 [GOOGLE OAUTH] User Email: ${result.user.email}');
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Access Token length: ${result.tokens.accessToken.length}',
      );

      // Step 4: Save tokens to secure storage
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] Step 8: Saving tokens to secure storage...',
      );
      await _storageService.saveAccessToken(result.tokens.accessToken);
      if (result.tokens.refreshToken != null) {
        await _storageService.saveRefreshToken(result.tokens.refreshToken!);
        CommonLogger.debug('🟢 [GOOGLE OAUTH] Refresh token saved');
      }
      await _storageService.saveUserId(result.user.id);
      await _storageService.saveUserEmail(result.user.email);
      if (result.user.displayName != null &&
          result.user.displayName!.isNotEmpty) {
        await _storageService.saveUserDisplayName(result.user.displayName!);
      }
      if (result.user.photoUrl != null && result.user.photoUrl!.isNotEmpty) {
        await _storageService.saveUserPhotoUrl(result.user.photoUrl!);
      }
      await _storageService.saveTokenExpiry(result.tokens.expiresAt);

      CommonLogger.info(
          '🟢 [GOOGLE OAUTH] Step 9: All tokens saved successfully');
      await ReferralInstallStore.instance.clearPendingReferralCode();
      CommonLogger.info(
        '🟢 [GOOGLE OAUTH] ✅ GOOGLE SIGN-IN COMPLETE! Returning success.',
      );

      return Right(_enrichedEntity(result.toEntity()));
    } on AuthException catch (e) {
      CommonLogger.error('🔴 [GOOGLE OAUTH] AuthException: ${e.message}');
      CommonLogger.error('🔴 [GOOGLE OAUTH] Code: ${e.code}');
      return Left(AuthFailure(e.message, code: e.code));
    } on NetworkException catch (e) {
      CommonLogger.error('🔴 [GOOGLE OAUTH] NetworkException: ${e.message}');
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      CommonLogger.error('🔴 [GOOGLE OAUTH] ServerException: ${e.message}');
      CommonLogger.error('🔴 [GOOGLE OAUTH] Status Code: ${e.statusCode}');
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      CommonLogger.error('🔴 [GOOGLE OAUTH] Unexpected error: $e');
      CommonLogger.error('🔴 [GOOGLE OAUTH] Error type: ${e.runtimeType}');
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResultEntity>> demoLogin() async {
    try {
      final result = await _dataSource.demoLogin();

      // Save tokens to secure storage
      await _storageService.saveAccessToken(result.tokens.accessToken);
      if (result.tokens.refreshToken != null) {
        await _storageService.saveRefreshToken(result.tokens.refreshToken!);
      }
      await _storageService.saveUserId(result.user.id);
      await _storageService.saveUserEmail(result.user.email);
      await _storageService.saveTokenExpiry(result.tokens.expiresAt);

      return Right(_enrichedEntity(result.toEntity()));
    } on AuthException catch (e) {
      return Left(AuthFailure(e.message, code: e.code));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> logout() async {
    final userId = await _storageService.getUserId();
    final refreshToken = await _storageService.getRefreshToken();
    try {
      await _dataSource.logout(refreshToken: refreshToken);
      await _storageService.clearAuthData();
      UserContext.instance.invalidate(); // evict in-memory cache
      if (userId != null && userId.isNotEmpty) {
        await SessionPersistenceService.instance.clear(userId);
      }
      return const Right(null);
    } catch (e) {
      // Even if API call fails, clear local data
      await _storageService.clearAuthData();
      UserContext.instance.invalidate();
      if (userId != null && userId.isNotEmpty) {
        await SessionPersistenceService.instance.clear(userId);
      }
      return const Right(null);
    }
  }

  @override
  Future<Either<Failure, AuthTokensEntity>> refreshToken(
    String refreshToken,
  ) async {
    try {
      final result = await _dataSource.refreshToken(refreshToken);

      // Save new tokens
      await _storageService.saveAccessToken(result.accessToken);
      if (result.refreshToken != null) {
        await _storageService.saveRefreshToken(result.refreshToken!);
      }
      await _storageService.saveTokenExpiry(result.expiresAt);

      return Right(result.toEntity());
    } on AuthException catch (e) {
      return Left(AuthFailure(e.message, code: e.code));
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, bool>> checkAuthStatus() async {
    try {
      final accessToken =
          await _storageService.getAccessToken(checkExpiry: false);
      if (accessToken == null) return const Right(false);

      final isExpired = await _storageService.isTokenExpired();
      if (isExpired) {
        // Try to refresh token
        final refreshToken = await _storageService.getRefreshToken();
        if (refreshToken == null) return const Right(false);

        final result = await this.refreshToken(refreshToken);
        return result.fold(
          (failure) {
            // Invalid or expired session — treat as logged out.
            if (failure is AuthFailure) return const Right(false);
            if (failure is ServerFailure &&
                _isInvalidSessionStatus(failure.code)) {
              return const Right(false);
            }
            // Transient network/5xx — propagate so UI can retry without login flash.
            return Left(failure);
          },
          (tokens) => const Right(true),
        );
      }

      return const Right(true);
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResultEntity?>> getCurrentUser() async {
    try {
      CommonLogger.debug(
        '📦 Retrieving stored credentials...',
        tag: 'AuthRepository',
      );

      final userId = await _storageService.getUserId();
      final email = await _storageService.getUserEmail();
      final displayName = await _storageService.getUserDisplayName();
      final storedPhotoUrl = await _storageService.getUserPhotoUrl();
      final accessToken = await _storageService.getAccessToken();
      final refreshToken = await _storageService.getRefreshToken();
      final expiry = await _storageService.getTokenExpiry();

      CommonLogger.debug(
        '🔍 Retrieved from storage - userId: "${userId ?? 'NULL'}" (length: ${userId?.length ?? 0}), email: "${email ?? 'NULL'}"',
        tag: 'AuthRepository',
      );

      // CRITICAL: Validate all required fields including non-empty strings
      if (userId == null ||
          userId.isEmpty ||
          email == null ||
          email.isEmpty ||
          accessToken == null ||
          accessToken.isEmpty ||
          accessToken.isEmpty ||
          expiry == null) {
        CommonLogger.warning(
          '⚠️ Validation failed - userId: ${userId == null ? 'NULL' : userId.isEmpty ? 'EMPTY' : 'OK'}, '
          'email: ${email == null ? 'NULL' : email.isEmpty ? 'EMPTY' : 'OK'}, '
          'accessToken: ${accessToken == null ? 'NULL' : accessToken.isEmpty ? 'EMPTY' : 'OK'}',
          tag: 'AuthRepository',
        );

        return const Right(null);
      }

      CommonLogger.info(
        '✅ All stored credentials validated successfully',
        tag: 'AuthRepository',
      );

      final resolvedDisplayName =
          (displayName != null && displayName.trim().isNotEmpty)
              ? displayName
              : _nameFromIdToken(accessToken);

      // Reconstruct user and auth result from stored data
      final userEntity = _userWithRolesFromToken(
        UserEntity(
          id: userId,
          email: email,
          displayName: resolvedDisplayName,
          photoUrl: storedPhotoUrl ?? _pictureFromIdToken(accessToken),
          authMethod: 'stored', // Could be tracked separately if needed
        ),
        accessToken,
      );

      final tokensEntity = AuthTokensEntity(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: expiry,
      );

      final authResult = AuthResultEntity(
        user: userEntity,
        tokens: tokensEntity,
      );

      CommonLogger.debug(
        '✅ Returning AuthResultEntity with userId: "$userId"',
        tag: 'AuthRepository',
      );

      // Session restore must warm UserContext — ProductTelemetry only reads
      // cachedUserId synchronously; without this, user_id stays blank after refresh.
      UserContext.instance.populate(
        accessToken: accessToken,
        userId: userId,
        email: email,
      );

      return Right(authResult);
    } catch (e) {
      CommonLogger.error(
        '❌ Error in getCurrentUser',
        tag: 'AuthRepository',
        error: e,
      );
      return Left(UnknownFailure(e.toString()));
    }
  }

  UserEntity _userWithRolesFromToken(UserEntity user, String accessToken) {
    final roles = <String>[
      ...TokenExtractor.extractRoles(accessToken),
      ...TokenExtractor.extractScopes(accessToken),
    ];
    return user.copyWith(roles: roles);
  }

  String? _pictureFromIdToken(String? token) {
    if (token == null || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return null;
      final picture = payload['picture'];
      return picture is String && picture.trim().isNotEmpty
          ? picture.trim()
          : null;
    } catch (_) {
      return null;
    }
  }

  String? _nameFromIdToken(String? token) {
    if (token == null || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return null;
      final name = payload['name'] ??
          payload['full_name'] ??
          payload['preferred_username'];
      return name is String && name.trim().isNotEmpty ? name.trim() : null;
    } catch (_) {
      return null;
    }
  }

  AuthResultEntity _enrichedEntity(AuthResultEntity entity) => AuthResultEntity(
        user: _userWithRolesFromToken(entity.user, entity.tokens.accessToken),
        tokens: entity.tokens,
      );

  static bool _isInvalidSessionStatus(String? code) {
    final status = int.tryParse(code ?? '');
    return status == 401 || status == 403;
  }

  @override
  Future<Either<Failure, void>> requestPasswordReset(String email) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return const Right(null);
      }
      await _identityDataSource.requestPasswordReset(email);
      return const Right(null);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> confirmPasswordReset({
    String? token,
    String? code,
    required String newPassword,
  }) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return const Right(null);
      }
      await _identityDataSource.confirmPasswordReset(
        token: token,
        code: code,
        newPassword: newPassword,
      );
      return const Right(null);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResultEntity>> confirmVerifyEmail({
    String? token,
    String? code,
  }) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        final mock = AuthResultModel(
          user: UserModel(
            id: 'verified-user',
            email: 'verified@example.com',
            authMethod: 'identity',
          ),
          tokens: AuthTokensModel(
            accessToken: 'mock-access-token',
            refreshToken: 'mock-refresh-token',
            expiresAt: DateTime.now().add(const Duration(hours: 1)),
          ),
        );
        return _persistAuthResult(mock);
      }
      final result = await _identityDataSource.confirmVerifyEmail(
        token: token,
        code: code,
      );
      return _persistAuthResult(result);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> resendVerifyEmail(String email) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return const Right(null);
      }
      await _identityDataSource.resendVerifyEmail(email);
      return const Right(null);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return const Right(null);
      }
      await _identityDataSource.changePassword(
        email: email,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return const Right(null);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> requestAccountDeletion({
    required String feedback,
  }) async {
    try {
      if (!_featureFlags.useRealBackendAPI) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return const Right(null);
      }

      final token = await _storageService.getAccessToken(checkExpiry: false);
      if (token == null) {
        return const Left(AuthFailure('Not authenticated'));
      }

      await _identityDataSource.requestAccountDeletion(
        token: token,
        feedback: feedback,
      );

      return const Right(null);
    } on NetworkException catch (e) {
      return Left(NetworkFailure(e.message));
    } on ServerException catch (e) {
      return Left(ServerFailure(e.message, code: e.statusCode.toString()));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResultEntity>> persistWebSession({
    required String userId,
    required String email,
    String? displayName,
    String? accessToken,
    String? refreshToken,
    int? expiresInSeconds,
  }) async {
    try {
      await _storageService.saveCookieSessionUser(
        userId: userId,
        email: email,
        displayName: displayName,
      );

      final resolvedAccessToken = accessToken ?? 'bff_cookie_session';
      final expiresAt = accessToken != null
          ? DateTime.now().add(
              Duration(seconds: expiresInSeconds ?? 3600),
            )
          : DateTime.now().add(const Duration(days: 7));

      await _storageService.saveAccessToken(resolvedAccessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _storageService.saveRefreshToken(refreshToken);
      }
      await _storageService.saveUserId(userId);
      await _storageService.saveUserEmail(email);
      if (displayName != null) {
        await _storageService.saveUserDisplayName(displayName);
      }
      await _storageService.saveTokenExpiry(expiresAt);

      final userEntity = UserEntity(
        id: userId,
        email: email,
        displayName: displayName,
        authMethod: accessToken != null ? 'web_bff' : 'web_cookie',
      );
      final tokensEntity = AuthTokensEntity(
        accessToken: resolvedAccessToken,
        refreshToken: refreshToken,
        expiresAt: expiresAt,
      );
      final authResult =
          AuthResultEntity(user: userEntity, tokens: tokensEntity);

      UserContext.instance.populate(
        accessToken: resolvedAccessToken,
        userId: userId,
        email: email,
      );

      return Right(_enrichedEntity(authResult));
    } catch (e) {
      return Left(UnknownFailure(e.toString()));
    }
  }
}
