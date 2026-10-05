import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'cupertino_glass.dart';

class CupertinoMoreMenu extends StatelessWidget {
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenSocialMedia;

  const CupertinoMoreMenu({
    super.key,
    required this.onOpenFavorites,
    required this.onOpenSocialMedia,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      color: const Color(0x99121720),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.white.withOpacity(0.2)),
      ),
      offset: const Offset(0, 50),
      onSelected: (value) {
        if (value == 0) onOpenFavorites();
        if (value == 1) onOpenSocialMedia();
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 0,
          child: Row(
            children: const [
              Icon(CupertinoIcons.star_fill, color: Colors.white, size: 20),
              SizedBox(width: 12),
              Text('Punts Preferits', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 1,
          child: Row(
            children: const [
              Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 20),
              SizedBox(width: 12),
              Text('Comunitat & Xarxes', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
      ],
      child: IgnorePointer(
        child: CupertinoGlassIconButton(
          icon: CupertinoIcons.ellipsis,
          tooltip: 'Més opcions',
          size: 48,
          onPressed: () {},
        ),
      ),
    );
  }
}
