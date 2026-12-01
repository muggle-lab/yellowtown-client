import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const kakaoReturnUri = 'com.mugglelab.yellowtown://login-callback';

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
        if (mounted) setState(() => error = '카카오 인증을 마치지 못했어요. 다시 시도해 주세요.');
      },
    );
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  Future<void> login() async {
    if (launching) return;
    setState(() {
      launching = true;
      error = null;
    });
    try {
      final opened = await auth.signInWithOAuth(
        OAuthProvider.kakao,
        redirectTo: kakaoReturnUri,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('launch failed');
    } catch (_) {
      if (mounted) setState(() => error = '카카오 로그인 화면을 열 수 없어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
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
                            color: Color(0xff232e3d),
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
                            onPressed: launching ? null : login,
                          ),
                          const SizedBox(height: 12),
                          _LoginButton(
                            kakao: false,
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('애플 로그인 연동을 준비하고 있어요.'),
                                ),
                              );
                            },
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
      child: Row(
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 24,
              child: kakao
                  ? const Icon(Icons.chat_bubble_rounded, size: 22)
                  : const Icon(Icons.apple, size: 24),
            ),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'WantedSans'),
            ),
          ),
          const SizedBox(width: 24),
        ],
      ),
    );
  }
}
