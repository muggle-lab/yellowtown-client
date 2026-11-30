import 'package:flutter/material.dart';

import 'catalog.dart';

class InstitutionBadge extends StatelessWidget {
  const InstitutionBadge(
    this.type, {
    super.key,
    this.size = 40,
    this.pin = false,
  });

  final InstitutionType type;
  final double size;
  final bool pin;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: type.color,
      borderRadius: BorderRadius.circular(pin ? size / 2 : size * .3),
      border: pin
          ? Border.all(color: const Color(0xff332e22), width: 1.5)
          : null,
      boxShadow: pin
          ? const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 5,
                offset: Offset(0, 2),
              ),
            ]
          : null,
    ),
    child: Icon(type.icon, size: size * .52, color: onBrandYellow),
  );
}
