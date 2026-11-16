import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';

/// Transparent top bar for the auth screens.
///
/// The purple app bar is dropped here on purpose: these screens float over the
/// aurora background, so a solid bar would cut the composition in half.
PreferredSizeWidget authAppBar(BuildContext context,
    {String backTo = '/welcome'}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return AppBar(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor:
        dark ? AppTheme.darkText : Theme.of(context).colorScheme.onSurface,
    systemOverlayStyle:
        dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    leading: IconButton(
      tooltip: 'Back',
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: () {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go(backTo);
        }
      },
    ),
  );
}

/// Brand mark + headline + supporting line shown above an auth form.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.auto_awesome_rounded,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: AppGradients.brand,
            borderRadius: BorderRadius.circular(17),
            boxShadow: AppShadows.brand(AppTheme.primaryColor, alpha: 0.30),
          ),
          child: Icon(icon, color: Colors.white, size: 25),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
