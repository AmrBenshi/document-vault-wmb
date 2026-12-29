import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../viewmodels/session_view_model.dart';
import '../viewmodels/sync_view_model.dart';

class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionViewModel?>();
    if (session == null) return const SizedBox.shrink();
    final sync = context.watch<SyncViewModel?>();
    final account = session.account;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Account & synchronization', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (!session.configured) ...[
          const Text('Firebase setup required'),
          const Text(
            'Your vault is available locally. Configure Firebase to enable account sign-in and cloud synchronization.',
          ),
        ] else if (account == null) ...[
          const Text('Guest mode'),
          const Text(
            'Sign in to synchronize an account vault. Guest documents remain in the local guest vault.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const _AuthDialog(),
            ),
            icon: const Icon(Icons.login),
            label: const Text('Sign in or register'),
          ),
        ] else ...[
          Text('Signed in as', style: theme.textTheme.bodySmall),
          Text(account.email, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (sync != null) ...[
            _SyncDetails(sync: sync),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: sync.status == SyncStatus.syncing
                  ? null
                  : sync.requestSync,
              icon: const Icon(Icons.sync),
              label: const Text('Sync now'),
            ),
          ],
          OutlinedButton.icon(
            onPressed: () => _signOut(context, session),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
        if (session.sessionWarning != null) ...[
          const SizedBox(height: 8),
          Text(
            session.sessionWarning!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const Divider(height: 32),
      ],
    );
  }

  Future<void> _signOut(BuildContext context, SessionViewModel session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'This account vault stays on this device. Unsynced changes will remain available when you sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await session.signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sign out. Please try again.'),
          ),
        );
      }
    }
  }
}

class _SyncDetails extends StatelessWidget {
  const _SyncDetails({required this.sync});
  final SyncViewModel sync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, label, detail) = switch (sync.status) {
      SyncStatus.waiting => (
        Icons.cloud_outlined,
        'Waiting to sync',
        'Local changes are saved on this device.',
      ),
      SyncStatus.syncing => (
        Icons.sync,
        'Synchronizing…',
        'Your local vault remains available.',
      ),
      SyncStatus.upToDate => (
        Icons.cloud_done_outlined,
        'Up to date',
        'Confirmed by the cloud server.',
      ),
      SyncStatus.pending => (
        Icons.cloud_upload_outlined,
        'Changes pending',
        'New changes will sync automatically.',
      ),
      SyncStatus.retry => (
        Icons.cloud_off_outlined,
        'Cloud unavailable',
        sync.errorMessage ??
            'Your changes are saved locally. Retrying automatically.',
      ),
    };
    final last = sync.lastSyncedAt;
    final localizations = MaterialLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
            ],
          ),
          if (sync.status == SyncStatus.syncing) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 8),
          Text(detail),
          Text('Pending records: ${sync.pendingCount?.toString() ?? '—'}'),
          if (last != null)
            Text(
              'Last sync: ${localizations.formatShortDate(last)} ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(last))}',
            ),
        ],
      ),
    );
  }
}

class _AuthDialog extends StatefulWidget {
  const _AuthDialog();

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false, _busy = false, _visible = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SessionViewModel>().authenticate(
        _email.text.trim(),
        _password.text,
        register: _register,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is StateError
            ? e.message
            : 'Authentication failed. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(_register ? 'Create account' : 'Sign in'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                    ? null
                    : 'Enter a valid email address.';
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: !_visible,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Password',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _visible ? 'Hide password' : 'Show password',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _visible = !_visible),
                  icon: Icon(
                    _visible ? Icons.visibility_off : Icons.visibility,
                  ),
                ),
              ),
              validator: (value) => (value ?? '').length < 6
                  ? 'Enter at least six characters.'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _register = !_register;
                      _error = null;
                    }),
              child: Text(
                _register
                    ? 'Already have an account? Sign in'
                    : 'Create a new account',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            _busy
                ? 'Please wait…'
                : _register
                ? 'Register'
                : 'Sign in',
          ),
        ),
      ],
    ),
  );
}
