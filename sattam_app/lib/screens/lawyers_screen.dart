import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sattam_app/l10n/app_localizations.dart';
import 'lawyer_profile_screen.dart';
import '../theme/app_theme.dart';
import '../services/supabase_service.dart';

class LawyersScreen extends StatefulWidget {
  const LawyersScreen({super.key});

  @override
  State<LawyersScreen> createState() => _LawyersScreenState();
}

class _LawyersScreenState extends State<LawyersScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _allLawyers = [];
  List<Map<String, dynamic>> _filteredLawyers = [];
  bool _isLoading = true;
  bool _hasError = false;
  int _selectedFilter = 0;

  final List<String> _filterKeys = [
    'all',
    'criminal',
    'family',
    'civil',
    'corporate'
  ];

  @override
  void initState() {
    super.initState();
    _fetchLawyers();
    _searchController.addListener(_applyFilters);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchLawyers() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final dbLawyers = await SupabaseService.getVerifiedLawyers();
      if (mounted) {
        setState(() {
          _allLawyers = dbLawyers
              .where((l) => l['id'] != null && l['status'] == 'verified')
              .toList();
          // Sort by rating descending
          _allLawyers.sort((a, b) {
            final ratingA = double.tryParse(a['rating']?.toString() ?? '') ?? 0.0;
            final ratingB = double.tryParse(b['rating']?.toString() ?? '') ?? 0.0;
            return ratingB.compareTo(ratingA);
          });
          _filteredLawyers = List.from(_allLawyers);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _allLawyers = [];
          _filteredLawyers = [];
          _hasError = true;
          _isLoading = false;
        });
      }
    }
  }

  void _applyFilters() {
    final query = _searchController.text.toLowerCase().trim();

    setState(() {
      _filteredLawyers = _allLawyers.where((lawyer) {
        // 1. Search Query Match
        final name = (lawyer['name']?.toString() ?? '').toLowerCase();
        final loc = (lawyer['loc']?.toString() ?? lawyer['location']?.toString() ?? '').toLowerCase();
        final spec = (lawyer['spec']?.toString() ?? lawyer['specialization']?.toString() ?? '').toLowerCase();
        
        final matchesSearch = name.contains(query) || loc.contains(query) || spec.contains(query);

        // 2. Category Match
        bool matchesCategory = true;
        if (_selectedFilter != 0) { // If not "All"
           final categoryKey = _filterKeys[_selectedFilter];
           matchesCategory = spec.contains(categoryKey);
        }

        return matchesSearch && matchesCategory;
      }).toList();
    });
  }

  List<String> _getFilters(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return [
      l10n.allFilters,
      l10n.catCriminalLaw,
      l10n.catFamilyLaw,
      l10n.catCivilLaw,
      l10n.catCorporateLaw
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        elevation: 0,
        centerTitle: true,
        title: Text(
          AppLocalizations.of(context)!.lawyersNearYou,
          style: AppTheme.font(
            color: AppTheme.ivory,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.filter_list_rounded, color: AppTheme.ivory),
            onPressed: () {},
          ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                children: [
                  // Search Bar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: context.colors.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, color: context.colors.textMuted, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: AppTheme.font(color: context.colors.textPrimary, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(context)!.searchLawyers,
                              hintStyle: AppTheme.font(color: context.colors.textMuted, fontSize: 15),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Horizontal Filters
                  SizedBox(
                    height: 36,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _getFilters(context).length,
                      itemBuilder: (context, index) {
                        final isSelected = _selectedFilter == index;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedFilter = index);
                            _applyFilters();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.only(right: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: isSelected ? context.colors.primaryContainer : context.colors.surfaceContainer,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: isSelected ? context.colors.primaryContainer : context.colors.borderSubtle),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _getFilters(context)[index],
                              style: AppTheme.font(
                                color: isSelected ? AppTheme.ivory : context.colors.textPrimary,
                                fontSize: 14,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Lawyer Cards
                  _isLoading
                      ? Center(child: CircularProgressIndicator(color: context.colors.primary))
                      : _hasError
                          ? _buildEmptyState(
                              icon: Icons.cloud_off_rounded,
                              title: 'Could not load verified lawyers',
                              subtitle: 'Check your connection and try again.',
                              actionLabel: 'Retry',
                              onAction: _fetchLawyers,
                            )
                          : _filteredLawyers.isEmpty
                              ? _buildEmptyState(
                                  icon: Icons.gavel_rounded,
                                  title: _allLawyers.isEmpty
                                      ? 'No verified lawyers yet'
                                      : 'No matching lawyers',
                                  subtitle: _allLawyers.isEmpty
                                      ? 'Consultations are only available with Bar Council–verified lawyers.'
                                      : 'Try a different search term or category filter.',
                                )
                              : _buildLawyerList(_filteredLawyers),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 52, color: context.colors.textMuted),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTheme.font(
              color: context.colors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTheme.font(color: context.colors.textMuted, fontSize: 14),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: context.colors.primary),
              onPressed: onAction,
              child: Text(actionLabel, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLawyerList(List<Map<String, dynamic>> lawyers) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lawyers.length,
      separatorBuilder: (context, index) => Divider(color: context.colors.borderSubtle, height: 32),
      itemBuilder: (context, index) {
        final lawyer = lawyers[index];
        return _buildLawyerCard(lawyer);
      },
    );
  }

  Widget _buildLawyerCard(Map<String, dynamic> data) {
    // Normalize data for the profile screen (preserve id & status for verified-only booking)
    final normalizedData = {
      'id': data['id'],
      'status': data['status'],
      'name': data['name'] ?? 'Unknown',
      'image': data['image'] ?? 'https://ui-avatars.com/api/?name=${data['name']?.replaceAll(" ", "+") ?? "Lawyer"}&background=random',
      'rating': data['rating'] ?? 0.0,
      'reviews': data['reviews'] ?? 0,
      'location': data['location'] ?? data['loc'] ?? 'Unknown',
      'experience': data['experience'] ?? data['exp'] ?? 'Unknown',
      'specialties': data['specialization'] != null 
          ? [data['specialization']] 
          : (data['spec'] != null ? [data['spec']] : ['General Practice']),
      'languages': ['English', 'Tamil'], // Default languages
    };

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => LawyerProfileScreen(lawyer: normalizedData),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Profile Image
        Container(
          width: 80,
          height: 100,
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.colors.borderSubtle),
          ),
          child: Center(
            child: Icon(Icons.person_rounded, color: context.colors.textMuted, size: 40),
          ),
        ),
        const SizedBox(width: 16),
        // Details
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    data['name'] ?? 'Unknown',
                    style: AppTheme.font(
                      color: context.colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.star_rounded, color: context.colors.textPrimary, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        (data['rating']?.toString()) ?? '0.0',
                        style: AppTheme.font(
                          color: context.colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        ' (${data['reviews']?.toString() ?? '0'})',
                        style: AppTheme.font(
                          color: context.colors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${data['specialization'] ?? data['spec'] ?? ''} • ${data['experience'] ?? data['exp'] ?? ''}',
                    style: AppTheme.font(
                      color: context.colors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    data['dist'] ?? '',
                    style: AppTheme.font(
                      color: context.colors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, color: context.colors.textMuted, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        data['location'] ?? data['loc'] ?? '',
                        style: AppTheme.font(
                          color: context.colors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: context.colors.borderSubtle),
                    ),
                    child: Icon(Icons.phone_in_talk_rounded, color: context.colors.textPrimary, size: 18),
                  ),
                ],
              )
            ],
          ),
        ),
      ],
    ),
    );
  }
}
