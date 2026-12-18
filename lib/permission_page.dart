import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PermissionPage extends StatelessWidget {
  const PermissionPage({
    super.key,
    required this.preview,
    required this.title,
    required this.description,
    required this.primary,
    required this.secondary,
    required this.onAllow,
    this.error,
  });
  final Widget preview;
  final String title, description, primary, secondary;
  final VoidCallback? onAllow;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final bottom = math.max(26.0, MediaQuery.paddingOf(context).bottom);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (context, bounds) {
            final height = bounds.maxHeight;
            final mapHeight = math.max(
              158.0,
              math.min(height * 462 / 844, height - 348 - bottom),
            );
            return SingleChildScrollView(
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: mapHeight + 34,
                    child: ExcludeSemantics(child: preview),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: mapHeight),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(34),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1250442e),
                            blurRadius: 30,
                            offset: Offset(0, -6),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        bottom: false,
                        child: Center(
                          child: Container(
                            constraints: BoxConstraints(
                              minHeight: height - mapHeight,
                              maxWidth: 560,
                            ),
                            padding: EdgeInsets.fromLTRB(23, 37, 23, bottom),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    3,
                                    0,
                                    3,
                                    28,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: const TextStyle(
                                          color: Color(0xff202633),
                                          fontSize: 28,
                                          height: 1.29,
                                          letterSpacing: -1.25,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 15),
                                      Text(
                                        description,
                                        style: const TextStyle(
                                          color: Color(0xff626a78),
                                          fontSize: 15.5,
                                          height: 1.6,
                                          letterSpacing: -.45,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (error != null)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 16,
                                        ),
                                        child: Text(error!),
                                      ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xffffda54,
                                        ),
                                        foregroundColor: const Color(
                                          0xff292511,
                                        ),
                                        minimumSize: const Size.fromHeight(58),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            17,
                                          ),
                                        ),
                                      ),
                                      onPressed: onAllow,
                                      child: Text(
                                        primary,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -.4,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextButton(
                                      onPressed: onAllow == null
                                          ? null
                                          : () => Navigator.pop(context, false),
                                      child: Text(
                                        secondary,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          color: Color(0xff687180),
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
