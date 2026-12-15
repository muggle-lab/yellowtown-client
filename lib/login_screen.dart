import 'community/community_push.dart';
import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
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

  Future<void> openEmailLogin() async {
    if (launching || auth.currentSession != null) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const _EmailLoginScreen()));
    if (mounted &&
        auth.currentSession != null &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // 상태 표시줄이 오른쪽 위에만 있는 큰 화면(iPhone Duo 펼침 등)은
    // 상단 여백이 일반 iPhone(최대 약 62pt)보다 크다. 이때는 비어 있는
    // 왼쪽 위 구석에 닫기 버튼을 상태 표시줄과 같은 높이로 둔다.
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final statusOnRightOnly = topInset > 70;
    // 가로 모드는 상단 safe area가 0이라 닫기 버튼이 화면 끝에 붙는다.
    // 공지 화면과 같이 16pt 여백을 넣어 내비바를 내려 그린다.
    final media = MediaQuery.of(context);
    final landscapeTopGap =
        media.orientation == Orientation.landscape && media.padding.top == 0;
    return MediaQuery(
      data: landscapeTopGap
          ? media.copyWith(
              padding: media.padding.copyWith(top: 16),
              viewPadding: media.viewPadding.copyWith(top: 16),
            )
          : media,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.surface,
          elevation: 0,
          primary: !statusOnRightOnly,
          toolbarHeight: statusOnRightOnly ? topInset : null,
          leading: const CloseButton(),
        ),
        // 하단은 safe area와 여백을 더하지 않고 둘 중 큰 값만 쓴다(공지 화면과 동일).
        body: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              // 좌우 여백은 다른 화면 콘텐츠와 같은 20pt로 맞춘다.
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      Center(
                        child: RawGestureDetector(
                          behavior: HitTestBehavior.opaque,
                          gestures: {
                            LongPressGestureRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  LongPressGestureRecognizer
                                >(
                                  () => LongPressGestureRecognizer(
                                    duration: const Duration(seconds: 3),
                                  ),
                                  (recognizer) =>
                                      recognizer.onLongPress = openEmailLogin,
                                ),
                          },
                          child: Column(
                            children: [
                              Image.asset(
                                'assets/login-house.png',
                                width: 96,
                                height: 96,
                                excludeFromSemantics: true,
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
                            ],
                          ),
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
                              await communityPush.detach();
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
                        // Android에서는 애플 로그인을 보여주지 않는다.
                        if (kIsWeb ||
                            defaultTargetPlatform !=
                                TargetPlatform.android) ...[
                          const SizedBox(height: 12),
                          _LoginButton(
                            kakao: false,
                            onPressed: launching
                                ? null
                                : () => login(OAuthProvider.apple),
                          ),
                        ],
                      ],
                    ],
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

class _EmailLoginScreen extends StatefulWidget {
  const _EmailLoginScreen();

  @override
  State<_EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends State<_EmailLoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool submitting = false;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting) return;
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = '이메일과 비밀번호를 입력해 주세요.');
      return;
    }
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(
          () => error = switch (e.code) {
            'invalid_credentials' => '이메일 또는 비밀번호를 확인해 주세요.',
            'email_not_confirmed' => '이메일 인증이 필요해요. 인증을 완료한 후 로그인해 주세요.',
            'over_request_rate_limit' => '로그인 요청이 너무 많아요. 잠시 후 다시 시도해 주세요.',
            'email_provider_disabled' => '서버에서 이메일 로그인이 비활성화되어 있어요.',
            _ when e is AuthRetryableFetchException =>
              '서버에 연결하지 못했어요. 잠시 후 다시 시도해 주세요.',
            _ => '로그인을 완료하지 못했어요. (오류 코드: ${e.code ?? e.statusCode ?? 'auth'})',
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => error = '연결을 확인하고 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('이메일 로그인')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(labelText: '이메일'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => submit(),
              decoration: const InputDecoration(labelText: '비밀번호'),
            ),
            if (error != null) Text(error!),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: submitting ? null : submit,
              child: Text(submitting ? '로그인 중…' : '로그인'),
            ),
          ],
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
