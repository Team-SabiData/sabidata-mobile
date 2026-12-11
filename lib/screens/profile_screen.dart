import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/motif_header.dart';
import '../widgets/app_body.dart';
import '../widgets/app_feedback.dart';
import '../data/auth/auth_session.dart';
import '../data/api/auth_api.dart';
import '../data/api/wallet_api.dart';
import '../data/gamification/level.dart';
import '../data/prefs/dialect_prefs.dart';

/// Profil & réglages. Point d'entrée depuis l'en-tête du dashboard.
/// Complète la boucle d'auth (déconnexion) et regroupe les réglages
/// jusque-là sans écran (langues, dialecte, notifications).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _notifications = true;
  Map<String, dynamic>? _wallet;

  @override
  void initState() {
    super.initState();
    AuthApi().refreshMe().catchError((_) {}); // meilleur-effort : garde les valeurs connues
    _loadWallet();
  }

  Future<void> _loadWallet() async {
    try {
      final w = await WalletApi().getWallet();
      if (mounted) setState(() => _wallet = w);
    } catch (_) {
      // garde l'écran utilisable même hors-ligne ; le solde reste « — ».
    }
  }

  String get _balanceText => _wallet == null ? '—' : '${_wallet!['balanceFcfa']}';

  Future<void> _logout() async {
    // Révoque les sessions côté serveur (best-effort, ignore les erreurs réseau)
    final refresh = AuthSession.instance.refreshToken;
    if (refresh != null) {
      try { await AuthApi().logout(refresh); } catch (_) {}
    }
    if (!mounted) return;
    AuthSession.instance.clear(); // vide token + refresh + profil (mémoire + persistance)
    showAppSnack(context, 'Déconnexion réussie.');
    context.go('/preview');
  }

  Future<void> _editName() async {
    final current = AuthSession.instance.user.value?.name ?? '';
    final controller = TextEditingController(text: current);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le nom'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Votre nom'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (newName == null || newName.isEmpty || newName == current) return;
    try {
      await AuthApi().updateName(newName);
      if (mounted) showAppSnack(context, 'Nom mis à jour.');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur: ${e.toString()}');
    }
  }

  Future<void> _editContact() async {
    final profile = AuthSession.instance.user.value;
    final hasEmail = profile?.email != null && profile!.email!.isNotEmpty;
    final hasPhone = profile?.phone != null && profile!.phone!.isNotEmpty;

    // Choix : email ou téléphone
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier le contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasEmail) ListTile(
              leading: const Icon(Icons.email_rounded),
              title: const Text('Modifier l\'email'),
              subtitle: Text(profile.email!),
              onTap: () => Navigator.pop(ctx, 'email'),
            ),
            if (hasPhone) ListTile(
              leading: const Icon(Icons.phone_rounded),
              title: const Text('Modifier le téléphone'),
              subtitle: Text(profile.phone!),
              onTap: () => Navigator.pop(ctx, 'phone'),
            ),
            if (!hasEmail && !hasPhone)
              const Text('Aucun contact défini. Ajoutez un email ou un téléphone.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        ],
      ),
    );
    if (choice == null) return;
    if (!mounted) return;

    // Saisie du nouveau contact
    final controller = TextEditingController();
    final newContact = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(choice == 'email' ? 'Nouvel email' : 'Nouveau téléphone'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: choice == 'email' ? TextInputType.emailAddress : TextInputType.phone,
          decoration: InputDecoration(
            hintText: choice == 'email' ? 'vous@exemple.com' : '+226 XX XX XX XX',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Envoyer le code'),
          ),
        ],
      ),
    );
    if (newContact == null || newContact.isEmpty) return;

    try {
      final res = await AuthApi().requestContactChange(
        email: choice == 'email' ? newContact : null,
        phone: choice == 'phone' ? newContact : null,
      );
      final challengeId = res['challengeId'] as String;
      final sentTo = res['sentTo'] as String? ?? '';
      if (!mounted) return;
      showAppSnack(context, 'Code envoyé à $sentTo');

      // Vérification OTP
      final code = await _showOtpDialog(sentTo);
      if (code == null) return;
      await AuthApi().confirmContactChange(challengeId, code);
      if (mounted) showAppSnack(context, 'Contact mis à jour.');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur: ${e.toString()}');
    }
  }

  Future<String?> _showOtpDialog(String sentTo) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Code de vérification'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Entrez le code à 6 chiffres envoyé à $sentTo'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 8),
              decoration: const InputDecoration(
                hintText: '••••••',
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Vérifier'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AppBody(
        child: Column(
          children: [
            MotifHeader(
              motif: 'assets/motifs/motif_voix.png',
              title: 'Profil',
              height: 132,
              onBack: () => context.canPop() ? context.pop() : context.go('/dashboard'),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Identity card — données réelles du compte
                    ValueListenableBuilder<UserProfile?>(
                      valueListenable: AuthSession.instance.user,
                      builder: (_, profile, _) {
                        final name = profile?.name ?? 'Contributeur';
                        final contact = profile?.phone ?? profile?.email ?? '';
                        final lvl = LevelInfo.of(profile?.level ?? '', profile?.points ?? 0,
                            thresholds: profile?.levelThresholds);
                        final levelName = lvl.key[0].toUpperCase() + lvl.key.substring(1);
                        return Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppColors.primary.withValues(alpha: 0.12), AppColors.primary.withValues(alpha: 0.04)],
                            ),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 58, height: 58,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFFE11D28), Color(0xFFB3141E)],
                                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(profile?.initials ?? '?',
                                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name,
                                      maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                                    if (contact.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(contact,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                                    ],
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: lvl.color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(lvl.icon, size: 14, color: lvl.color),
                                    const SizedBox(width: 4),
                                    Text(levelName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: lvl.color)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    // Edit name button
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _editName,
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('Modifier le nom'),
                        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Contact change button
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _editContact,
                        icon: const Icon(Icons.alternate_email_rounded, size: 16),
                        label: const Text('Modifier email / téléphone'),
                        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Stats
                    ValueListenableBuilder<UserProfile?>(
                      valueListenable: AuthSession.instance.user,
                      builder: (_, profile, _) => Row(
                        children: [
                          Expanded(child: _StatTile(value: '${profile?.points ?? 0}', label: 'Points')),
                          const SizedBox(width: 10),
                          Expanded(child: _StatTile(value: '${profile?.contributionsValidated ?? 0}', label: 'Validées')),
                          const SizedBox(width: 10),
                          Expanded(child: _StatTile(value: _balanceText, label: 'FCFA')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text('Compte',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.05 * 12)),
                    const SizedBox(height: 10),
                    ValueListenableBuilder<UserProfile?>(
                      valueListenable: AuthSession.instance.user,
                      builder: (_, profile, _) {
                        final langs = DialectPrefs.langs.isNotEmpty
                            ? DialectPrefs.langs
                            : [
                                if ((profile?.language ?? '').isNotEmpty) profile!.language!,
                              ];
                        final dialect = DialectPrefs.dialect ?? profile?.dialect;
                        final region = DialectPrefs.region ?? profile?.region;
                        final consent = profile?.commercialConsent == true || DialectPrefs.consentAccepted;
                        return Column(
                          children: [
                            _InfoRow(
                              icon: Icons.person_rounded,
                              label: 'Nom',
                              value: (profile?.name ?? '').isEmpty ? 'Non défini' : profile!.name,
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              icon: Icons.mail_outline_rounded,
                              label: 'Email',
                              value: (profile?.email ?? '').isEmpty ? 'Non défini' : profile!.email!,
                            ),
                            if ((profile?.phone ?? '').isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _InfoRow(
                                icon: Icons.phone_iphone_rounded,
                                label: 'Téléphone',
                                value: profile!.phone!,
                              ),
                            ],
                            const SizedBox(height: 8),
                            _InfoRow(
                              icon: Icons.translate_rounded,
                              label: 'Langues',
                              value: langs.isEmpty ? 'Non défini' : langs.join(', '),
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              icon: Icons.record_voice_over_rounded,
                              label: 'Dialecte',
                              value: (dialect ?? '').isEmpty ? 'Non défini' : dialect!,
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              icon: Icons.place_rounded,
                              label: 'Région',
                              value: (region ?? '').isEmpty ? 'Non défini' : region!,
                            ),
                            const SizedBox(height: 8),
                            _InfoRow(
                              icon: Icons.gavel_rounded,
                              label: 'Consentement',
                              value: consent ? 'Usage commercial accepté' : 'Non accepté',
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 22),
                    const Text('Préférences',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.05 * 12)),
                    const SizedBox(height: 10),
                    // Notifications toggle
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_rounded, size: 20, color: AppColors.primary),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Text('Notifications',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                          ),
                          Switch(
                            value: _notifications,
                            activeThumbColor: Colors.white,
                            activeTrackColor: AppColors.primary,
                            inactiveThumbColor: Colors.white,
                            inactiveTrackColor: Colors.black.withValues(alpha: 0.1),
                            onChanged: (v) => setState(() => _notifications = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _SettingRow(
                      icon: Icons.support_agent_rounded,
                      label: 'Aide & support',
                      value: 'Chatbot & admin',
                      onTap: () => context.push('/support'),
                    ),
                    const SizedBox(height: 24),
                    // Logout
                    GestureDetector(
                      onTap: _logout,
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 56),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.red.withValues(alpha: 0.1),
                          border: Border.all(color: AppColors.red.withValues(alpha: 0.3), width: 1.5),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text('Se déconnecter',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.red)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String value;
  final String label;
  const _StatTile({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Text(value,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _SettingRow({required this.icon, required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            ),
            if (value.isNotEmpty)
              Flexible(
                child: Text(value,
                  textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
