import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/app_lock_cubit.dart';
import 'package:wallet/l10n/l10n.dart';

/// Draws the lock over [child], the app's navigator, while the app is locked.
/// What was open stays as it was, out of reach and unread by screen readers.
class AppLockGate extends StatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  @override
  void initState() {
    super.initState();
    // The prompt needs the app on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.read<AppLockCubit>().unlock());
    });
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLockCubit>().state;
    final hidden = lock.locked || lock.covered;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Always the same widgets around the navigator, or it would lose
        // its state when the lock comes and goes.
        ExcludeFocus(
          excluding: lock.locked,
          child: ExcludeSemantics(
            excluding: hidden,
            child: Offstage(offstage: hidden, child: widget.child),
          ),
        ),
        if (hidden) _LockScreen(locked: lock.locked),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({required this.locked});

  /// False when it only covers the app in the app switcher.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              if (locked) ...[
                const SizedBox(height: 16),
                Text(
                  context.l10n.appLocked,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: context.read<AppLockCubit>().unlock,
                  icon: const Icon(Icons.lock_open),
                  label: Text(context.l10n.unlock),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
