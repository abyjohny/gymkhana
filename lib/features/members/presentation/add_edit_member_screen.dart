import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/enums/app_enums.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';
import 'package:gymkhana/core/utils/date_formatter.dart';
import 'package:gymkhana/features/members/providers/members_provider.dart';
import 'package:gymkhana/features/plans/providers/plans_provider.dart';
import 'package:gymkhana/features/payments/providers/payments_provider.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/services/folder_manager.dart';

class AddEditMemberScreen extends ConsumerStatefulWidget {
  final String? memberId;
  const AddEditMemberScreen({super.key, this.memberId});

  @override
  ConsumerState<AddEditMemberScreen> createState() => _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends ConsumerState<AddEditMemberScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emergencyController = TextEditingController();
  final _addressController = TextEditingController();
  final _trainerController = TextEditingController();
  final _medicalController = TextEditingController();

  Gender _gender = Gender.male;
  DateTime? _dob;
  DateTime _joiningDate = DateTime.now();
  String? _tempPhotoPath;

  // Selected tag names
  final List<String> _selectedTags = [];
  List<String> _availableTags = [];

  // Initial plan enrollment values (only visible on ADD member)
  Plan? _selectedPlan;
  final _paymentAmountController = TextEditingController();
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _paymentNotesController = TextEditingController();

  bool _isEdit = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _isEdit = widget.memberId != null;
    _loadAvailableTags();
    if (_isEdit) {
      _loadMemberDetails();
    }
  }

  // Load tags dynamically from DB
  Future<void> _loadAvailableTags() async {
    final db = ref.read(databaseProvider);
    final tags = await (db.select(db.tags)).get();
    setState(() {
      _availableTags = tags.map((t) => t.name).toList();
    });
  }

  // Pre-populate fields on EDIT member
  Future<void> _loadMemberDetails() async {
    final memberIdInt = int.tryParse(widget.memberId!) ?? 0;
    final db = ref.read(databaseProvider);

    final member = await (db.select(db.members)..where((t) => t.id.equals(memberIdInt))).getSingleOrNull();
    if (member == null) return;

    // Load tags junction
    final junctions = await (db.select(db.memberTags)..where((t) => t.memberId.equals(memberIdInt))).get();
    final List<String> mTags = [];
    for (final j in junctions) {
      final tag = await (db.select(db.tags)..where((t) => t.id.equals(j.tagId))).getSingleOrNull();
      if (tag != null) mTags.add(tag.name);
    }

    setState(() {
      _nameController.text = member.fullName;
      _phoneController.text = member.phone;
      _emergencyController.text = member.emergencyContact;
      _addressController.text = member.address ?? '';
      _trainerController.text = member.trainerName ?? '';
      _medicalController.text = member.medicalNotes ?? '';
      _gender = member.gender;
      _dob = member.dateOfBirth;
      _joiningDate = member.joiningDate;
      _tempPhotoPath = member.photoName; // will represent name
      _selectedTags.addAll(mTags);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emergencyController.dispose();
    _addressController.dispose();
    _trainerController.dispose();
    _medicalController.dispose();
    _paymentAmountController.dispose();
    _paymentNotesController.dispose();
    super.dispose();
  }

  // Camera capture / photo picker handler
  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(source: source, imageQuality: 70);
      if (image == null) return;
      setState(() {
        _tempPhotoPath = image.path;
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to capture photo: $e')),
      );
    }
  }

  // Auto-calculated Expiry date preview
  DateTime? get _calculatedExpiryDate {
    if (_selectedPlan == null) return null;
    return DateTime(_joiningDate.year, _joiningDate.month + _selectedPlan!.durationInMonths, _joiningDate.day);
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      if (_isEdit) {
        final memberIdInt = int.parse(widget.memberId!);
        await ref.read(membersProvider.notifier).updateMember(
              memberId: memberIdInt,
              fullName: _nameController.text,
              phone: _phoneController.text,
              gender: _gender,
              dob: _dob,
              emergencyContact: _emergencyController.text,
              address: _addressController.text,
              joiningDate: _joiningDate,
              tempPhotoPath: _tempPhotoPath,
              trainerName: _trainerController.text,
              medicalNotes: _medicalController.text,
              selectedTagNames: _selectedTags,
            );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated successfully.')),
        );
      } else {
        // Create Member
        final memberId = await ref.read(membersProvider.notifier).addMember(
              fullName: _nameController.text,
              phone: _phoneController.text,
              gender: _gender,
              dob: _dob,
              emergencyContact: _emergencyController.text,
              address: _addressController.text,
              joiningDate: _joiningDate,
              tempPhotoPath: _tempPhotoPath,
              trainerName: _trainerController.text,
              medicalNotes: _medicalController.text,
              selectedTagNames: _selectedTags,
            );

        // If initial plan was selected, record the membership & initial transaction ledger
        if (_selectedPlan != null) {
          final paidAmount = CurrencyFormatter.toCents(_paymentAmountController.text);
          final totalPrice = _selectedPlan!.price + _selectedPlan!.joiningFee;

          await ref.read(membershipsListProvider.notifier).registerMembership(
                memberId: memberId,
                planId: _selectedPlan!.id,
                startDate: _joiningDate,
                priceCents: totalPrice,
                initialPaymentCents: paidAmount,
                paymentMethod: _paymentMethod,
                paymentNotes: _paymentNotesController.text,
              );
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Member registered successfully.')),
        );
      }

      context.pop();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plansState = ref.watch(plansProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Modify Profile' : 'New Admission'),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(top: BorderSide(color: theme.dividerColor)),
        ),
        child: ElevatedButton(
          onPressed: _isLoading ? null : _submitForm,
          child: _isLoading
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white))
              : Text(_isEdit ? 'Save Changes' : 'Confirm Registration'),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            // Photo Picker Card
            Center(
              child: Stack(
                children: [
                  _buildProfilePreview(),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: CircleAvatar(
                      backgroundColor: theme.colorScheme.primary,
                      radius: 20,
                      child: IconButton(
                        icon: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                        onPressed: () => _showPhotoOptionMenu(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Section: Personal Details
            Text('Personal Information', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Full Name *', prefixIcon: Icon(Icons.person)),
              validator: (v) => v == null || v.trim().isEmpty ? 'Please enter member name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone Number *', prefixIcon: Icon(Icons.phone)),
              validator: (v) => v == null || v.trim().length < 8 ? 'Please enter a valid phone number' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<Gender>(
                    value: _gender,
                    decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.wc)),
                    items: Gender.values.map((g) {
                      return DropdownMenuItem(value: g, child: Text(g.label));
                    }).toList(),
                    onChanged: (val) => setState(() => _gender = val!),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now().subtract(const Duration(days: 365 * 25)),
                        firstDate: DateTime(1920),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) setState(() => _dob = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Date of Birth', prefixIcon: Icon(Icons.cake)),
                      child: Text(
                        _dob == null ? 'Select Date' : DateFormatter.format(_dob),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emergencyController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Emergency Contact *', prefixIcon: Icon(Icons.contact_phone)),
              validator: (v) => v == null || v.trim().isEmpty ? 'Emergency contact name/number required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Home Address', prefixIcon: Icon(Icons.home)),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _joiningDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 30)),
                );
                if (picked != null) setState(() => _joiningDate = picked);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Joining Date *', prefixIcon: Icon(Icons.date_range)),
                child: Text(DateFormatter.format(_joiningDate)),
              ),
            ),
            const SizedBox(height: 24),

            // Section: Tag Selection
            Text('Member Classification Tags', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8.0,
              runSpacing: 4.0,
              children: _availableTags.map((tag) {
                final isSelected = _selectedTags.contains(tag);
                return FilterChip(
                  label: Text(tag),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedTags.add(tag);
                      } else {
                        _selectedTags.remove(tag);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Section: Fitness Profile details
            Text('Fitness Profile Notes', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _trainerController,
              decoration: const InputDecoration(labelText: 'Trainer Assigned', prefixIcon: Icon(Icons.sports)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _medicalController,
              decoration: const InputDecoration(labelText: 'Medical Notes (Allergies/Injuries)', prefixIcon: Icon(Icons.medical_services)),
            ),
            const SizedBox(height: 24),

            // Section: INITIAL MEMBERSHIP SUBSCRIPTION PLAN (Only visible during Add Member)
            if (!_isEdit) ...[
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Enroll Initial Membership Plan (Optional)',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 12),
              plansState.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) => Text('Error loading plans: $err'),
                data: (plansList) {
                  if (plansList.isEmpty) {
                    return Text(
                      'No packages set up. Create plans under "More Options" -> "Plans" to activate automatic expiry calculators.',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    );
                  }
                  return DropdownButtonFormField<Plan>(
                    value: _selectedPlan,
                    decoration: const InputDecoration(labelText: 'Choose Subscription Plan', prefixIcon: Icon(Icons.card_membership)),
                    items: plansList.map((plan) {
                      final total = plan.price + plan.joiningFee;
                      return DropdownMenuItem(
                        value: plan,
                        child: Text('${plan.name} (${plan.durationInMonths}m) - ${CurrencyFormatter.format(total)}'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedPlan = val;
                        if (val != null) {
                          final total = val.price + val.joiningFee;
                          _paymentAmountController.text = (total / 100.0).toStringAsFixed(2);
                        }
                      });
                    },
                  );
                },
              ),
              if (_selectedPlan != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Automatically Calculated Dates:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
                      ),
                      const SizedBox(height: 6),
                      Text('Start Date: ${DateFormatter.format(_joiningDate)}'),
                      const SizedBox(height: 2),
                      Text(
                        'Expiry Date: ${DateFormatter.format(_calculatedExpiryDate)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _paymentAmountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Paid Amount *', prefixIcon: Icon(Icons.monetization_on)),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Please enter paid amount';
                          if (double.tryParse(v) == null) return 'Invalid number';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<PaymentMethod>(
                        value: _paymentMethod,
                        decoration: const InputDecoration(labelText: 'Method', prefixIcon: Icon(Icons.payment)),
                        items: PaymentMethod.values.where((m) => m != PaymentMethod.none).map((m) {
                          return DropdownMenuItem(value: m, child: Text(m.label));
                        }).toList(),
                        onChanged: (val) => setState(() => _paymentMethod = val!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _paymentNotesController,
                  decoration: const InputDecoration(labelText: 'Payment Transaction Notes', prefixIcon: Icon(Icons.edit_note)),
                ),
              ],
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildProfilePreview() {
    if (_tempPhotoPath == null || _tempPhotoPath!.isEmpty) {
      return CircleAvatar(
        radius: 64,
        backgroundColor: Colors.grey.shade200,
        child: Icon(Icons.person, color: Colors.grey.shade400, size: 64),
      );
    }

    if (_tempPhotoPath!.startsWith('member_')) {
      final realPath = FolderManager.instance.getPhotoPath(_tempPhotoPath!);
      return CircleAvatar(
        radius: 64,
        backgroundImage: FileImage(File(realPath)),
      );
    }

    return CircleAvatar(
      radius: 64,
      backgroundImage: FileImage(File(_tempPhotoPath!)),
    );
  }

  void _showPhotoOptionMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Upload from Gallery'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Capture with Camera'),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage(ImageSource.camera);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
