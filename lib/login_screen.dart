import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _kakaoNativeKey = 'bc3410f6268f375db2d0faf6603340ce';
const _loginReturnUri = 'com.mugglelab.yellowtown://login-callback';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final auth = Supabase.instance.client.auth;
  late final StreamSubscription<AuthState> subscription;
  bool launching = false;
  String? error;

  @override
  void initState() {
    super.initState();
    subscription = auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;
        if (state.event == AuthChangeEvent.signedIn &&
            state.session != null &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        } else {
          setState(() {});
        }
      },
      onError: (Object _) {
        if (mounted) setState(() => error = '인증을 마치지 못했어요. 다시 시도해 주세요.');
      },
    );
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  Future<void> signInNatively(OAuthProvider provider) async {
    final nonce = auth.generateRawNonce();
    final digest = sha256.convert(utf8.encode(nonce)).toString();
    String? idToken;
    String? accessToken;
    if (provider == OAuthProvider.apple) {
      try {
        final credential = await SignInWithApple.getAppleIDCredential(
          scopes: [AppleIDAuthorizationScopes.email],
          nonce: digest,
        );
        idToken = credential.identityToken;
      } on SignInWithAppleAuthorizationException catch (e) {
        if (e.code == AuthorizationErrorCode.canceled) return;
        rethrow;
      }
    } else {
      await kakao.KakaoSdk.init(nativeAppKey: _kakaoNativeKey);
      try {
        final token = await kakao.isKakaoTalkInstalled()
            ? await kakao.UserApi.instance.loginWithKakaoTalk(nonce: digest)
            : await kakao.UserApi.instance.loginWithKakaoAccount(nonce: digest);
        idToken = token.idToken;
        accessToken = token.accessToken;
        if (idToken == null || idToken.isEmpty) {
          if (mounted) {
            setState(
              () => error =
                  '카카오가 ID 토큰을 발급하지 않았어요. 카카오 로그인 OpenID Connect 설정을 확인해 주세요.',
            );
          }
          return;
        }
      } on PlatformException catch (e) {
        if (e.code == 'CANCELED') return;
        rethrow;
      } on kakao.KakaoClientException catch (e) {
        if (e.reason == kakao.ClientErrorCause.cancelled) return;
        rethrow;
      }
    }
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Missing ID token');
    }
    await auth.signInWithIdToken(
      provider: provider,
      idToken: idToken,
      accessToken: accessToken,
      nonce: nonce,
    );
  }

  Future<void> login(OAuthProvider provider) async {
    if (launching) return;
    setState(() {
      launching = true;
      error = null;
    });
    try {
      final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
      final android =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      if ((provider == OAuthProvider.apple && ios) ||
          (provider == OAuthProvider.kakao && (ios || android))) {
        await signInNatively(provider);
        return;
      }
      final opened = await auth.signInWithOAuth(
        provider,
        redirectTo: _loginReturnUri,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('launch failed');
    } on kakao.KakaoAuthException catch (e) {
      final code =
          RegExp(r'KOE[0-9]+').firstMatch(e.errorDescription ?? '')?.group(0) ??
          e.error.name;
      if (mounted) setState(() => error = '카카오에서 인증을 승인하지 않았어요. ($code)');
    } on kakao.KakaoClientException catch (e) {
      if (mounted) {
        setState(() => error = '카카오 SDK에서 인증을 완료하지 못했어요. (${e.reason.name})');
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => error = '기기에서 로그인 요청을 완료하지 못했어요. (${e.code})');
      }
    } on AuthException catch (e) {
      final audienceMismatch = e.message.contains('Unacceptable audience');
      if (mounted) {
        setState(
          () => error = audienceMismatch
              ? 'Supabase에 이 앱의 로그인 식별자가 등록되지 않았어요.'
              : '로그인 서버에서 세션을 만들지 못했어요. (${e.code ?? e.statusCode ?? 'auth'})',
        );
      }
    } catch (_) {
      final name = provider == OAuthProvider.apple ? '애플' : '카카오';
      if (mounted) setState(() => error = '$name 로그인을 완료하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        leading: const CloseButton(),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: LayoutBuilder(
              builder: (context, bounds) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (bounds.maxHeight - 24).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        Center(
                          child: Image.asset(
                            'assets/login-house.png',
                            width: 96,
                            height: 96,
                            excludeFromSemantics: true,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          '노란동네',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 32,
                            letterSpacing: -1,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 40),
                        const Spacer(),
                        if (error != null)
                          Text(error!, textAlign: TextAlign.center),
                        if (auth.currentSession != null)
                          TextButton(
                            onPressed: () async {
                              try {
                                await auth.signOut();
                              } catch (_) {
                                if (mounted) {
                                  setState(() => error = '로그아웃하지 못했어요.');
                                }
                              }
                            },
                            child: const Text('로그아웃'),
                          )
                        else ...[
                          _LoginButton(
                            kakao: true,
                            onPressed: launching
                                ? null
                                : () => login(OAuthProvider.kakao),
                          ),
                          const SizedBox(height: 12),
                          _LoginButton(
                            kakao: false,
                            onPressed: launching
                                ? null
                                : () => login(OAuthProvider.apple),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginButton extends StatelessWidget {
  const _LoginButton({required this.kakao, required this.onPressed});

  final bool kakao;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = kakao ? '카카오 로그인' : '애플 로그인';
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: kakao ? const Color(0xfffee500) : Colors.black,
        foregroundColor: kakao ? const Color(0xff191919) : Colors.white,
      ),
      onPressed: onPressed,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontFamily: 'WantedSans'),
      ),
    );
  }
}
