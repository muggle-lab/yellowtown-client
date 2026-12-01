import 'package:flutter/material.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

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
                        const _LoginButton(naver: true),
                        const SizedBox(height: 12),
                        const _LoginButton(naver: false),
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
  const _LoginButton({required this.naver});

  final bool naver;

  @override
  Widget build(BuildContext context) {
    final label = naver ? '네이버 로그인' : '애플 로그인';
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: naver ? const Color(0xff03c75a) : Colors.black,
        foregroundColor: naver ? const Color(0xff082512) : Colors.white,
      ),
      onPressed: () {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$label 연동을 준비하고 있어요.')));
      },
      child: Row(
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 24,
              child: naver
                  ? const Text(
                      'N',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'WantedSans',
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    )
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
