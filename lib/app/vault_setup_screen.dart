import 'package:flutter/material.dart';

import 'app_logo.dart';

class VaultSetupScreen extends StatelessWidget {
  const VaultSetupScreen({
    required this.isInitialSetup,
    required this.isBusy,
    required this.onChooseVault,
    this.currentVaultPath,
    this.errorMessage,
    super.key,
  });

  final bool isInitialSetup;
  final bool isBusy;
  final String? currentVaultPath;
  final String? errorMessage;
  final VoidCallback onChooseVault;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isUnavailable = currentVaultPath != null || errorMessage != null;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(
                      constraints.maxWidth < 480 ? 20 : 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const AppLogo(size: 40),
                            const SizedBox(width: 12),
                            Text(
                              'DoItStill',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Icon(
                          isUnavailable
                              ? Icons.folder_off_outlined
                              : Icons.folder_open_outlined,
                          size: 36,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          isUnavailable
                              ? 'Markdown vault unavailable'
                              : 'Connect a Markdown vault',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isUnavailable
                              ? 'Choose an accessible vault folder to continue. DoItStill will not fall back to old SQLite tasks.'
                              : 'Keep your tasks readable and editable as ordinary Markdown files in an Obsidian vault.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        if (currentVaultPath != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            'Saved folder',
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 4),
                          SelectableText(currentVaultPath!),
                        ],
                        if (errorMessage != null) ...[
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    errorMessage!,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        _VaultInfoRow(
                          icon: Icons.description_outlined,
                          title: 'Managed Markdown folders',
                          description: 'Tasks/ stores one file per task; Projects/ stores project boards and task statuses. Other vault notes are ignored.',
                        ),
                        if (isInitialSetup) ...[
                          const SizedBox(height: 16),
                          _VaultWarning(
                            message: 'First setup will permanently delete existing SQLite tasks and past sessions without a backup. App preferences and timer settings will be kept.',
                          ),
                        ],
                        const SizedBox(height: 26),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            key: const Key('vault-choose-folder-button'),
                            onPressed: isBusy ? null : onChooseVault,
                            icon: isBusy
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.folder_open_outlined),
                            label: Text(
                              isBusy
                                  ? 'Checking vault…'
                                  : isUnavailable
                                  ? 'Choose another folder'
                                  : 'Choose vault folder',
                            ),
                          ),
                        ),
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

class _VaultInfoRow extends StatelessWidget {
  const _VaultInfoRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                description,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VaultWarning extends StatelessWidget {
  const _VaultWarning({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onTertiaryContainer,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
