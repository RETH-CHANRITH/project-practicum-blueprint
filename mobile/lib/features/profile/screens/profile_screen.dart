import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';

/// SCR-07: Candidate Profile & Skill Management Screen.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameController = TextEditingController();
  final _roleController = TextEditingController();
  String _experienceLevel = 'entry';
  String _location = 'Phnom Penh';
  List<String> _selectedSkills = [];
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadProfile();
    });
  }

  void _loadProfile() {
    final profile = context.read<AuthProvider>().currentProfile;
    if (profile != null) {
      _nameController.text = profile.fullName;
      _roleController.text = profile.preferredRole;
      _experienceLevel = profile.experienceLevel;
      _location = profile.preferredLocation;
      _selectedSkills = List.from(profile.skills);
      setState(() {});
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _roleController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final auth = context.read<AuthProvider>();
    final current = auth.currentProfile;
    if (current == null) return;

    final updated = current.copyWith(
      fullName: _nameController.text.trim(),
      preferredRole: _roleController.text.trim(),
      experienceLevel: _experienceLevel,
      preferredLocation: _location,
      skills: _selectedSkills,
    );

    final success = await auth.updateProfile(updated);
    if (!mounted) return;
    if (success) {
      setState(() => _isEditing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  void _toggleSkill(String skill) {
    setState(() {
      if (_selectedSkills.contains(skill)) {
        _selectedSkills.remove(skill);
      } else {
        _selectedSkills.add(skill);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('Candidate Profile')),
        body: EmptyStateView(
          icon: Icons.person_outline,
          title: 'Sign In Required',
          message: 'Sign in to manage your profile and skills for AI job recommendations.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    final availableSkills = auth.availableSkills.isNotEmpty
        ? auth.availableSkills
        : ['Python', 'Flutter', 'SQL', 'Accounting', 'Communication', 'Sales', 'Customer Service'];

    return Scaffold(
      appBar: AppBar(
        title: Text('Candidate Profile', style: AppTextStyles.h2),
        actions: [
          IconButton(
            icon: Icon(_isEditing ? Icons.check : Icons.edit),
            onPressed: () {
              if (_isEditing) {
                _saveProfile();
              } else {
                setState(() => _isEditing = true);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar & Name Header
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: AppColors.primaryLight,
                    child: Text(
                      _nameController.text.isNotEmpty
                          ? _nameController.text[0].toUpperCase()
                          : 'C',
                      style: AppTextStyles.h1.copyWith(color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _nameController.text.isNotEmpty
                        ? _nameController.text
                        : 'Candidate',
                    style: AppTextStyles.h2,
                  ),
                  Text(
                    _roleController.text.isNotEmpty
                        ? _roleController.text
                        : 'Job Seeker',
                    style: AppTextStyles.subtitle,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Profile Fields
            Text('Basic Information', style: AppTextStyles.h3),
            const SizedBox(height: 12),
            CustomTextField(
              controller: _nameController,
              label: 'Full Name',
              hintText: 'Your name',
              keyboardType: TextInputType.name,
              onChanged: (_) {},
            ),
            const SizedBox(height: 14),
            CustomTextField(
              controller: _roleController,
              label: 'Preferred Role',
              hintText: 'e.g. Mobile Developer, Accountant',
              keyboardType: TextInputType.text,
              onChanged: (_) {},
            ),
            const SizedBox(height: 14),

            // Experience Level Selector
            Text('Experience Level', style: AppTextStyles.bodyMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['entry', 'junior', 'mid', 'senior'].map((level) {
                final isSelected = _experienceLevel == level;
                return ChoiceChip(
                  label: Text(level.toUpperCase()),
                  selected: isSelected,
                  onSelected: (val) => setState(() => _experienceLevel = level),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Skills Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Skills (${_selectedSkills.length})', style: AppTextStyles.h3),
                Text('Tap to toggle', style: AppTextStyles.caption),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: availableSkills.map((skill) {
                final isSelected = _selectedSkills.contains(skill);
                return FilterChip(
                  label: Text(skill),
                  selected: isSelected,
                  selectedColor: AppColors.primaryLight,
                  checkmarkColor: AppColors.primary,
                  onSelected: (_) => _toggleSkill(skill),
                );
              }).toList(),
            ),
            const SizedBox(height: 32),

            // Sign Out Button
            CustomButton(
              text: 'Sign Out',
              isOutlined: true,
              icon: Icons.logout,
              onPressed: () async {
                await context.read<AuthProvider>().logout();
                if (context.mounted) {
                  context.read<BookmarksProvider>().clear();
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRouter.login,
                    (route) => false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
