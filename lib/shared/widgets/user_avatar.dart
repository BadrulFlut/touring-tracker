import 'package:flutter/material.dart';

import '../ui/map_ui.dart';

/// Avatar pengguna — satu gaya di seluruh aplikasi (lingkaran hitam + inisial, atau foto).
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.photoUrl, this.radius = 20, this.color = Ink2.ink});

  final String name;
  final String? photoUrl;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Avatar2(name: name, photoUrl: photoUrl, color: color, size: radius * 2, ring: Colors.transparent);
}
