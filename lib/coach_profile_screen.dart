import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'cloudinary_upload_service.dart';

class CoachProfileScreen extends StatefulWidget {
  const CoachProfileScreen({super.key});

  @override
  State<CoachProfileScreen> createState() => _CoachProfileScreenState();
}

class _CoachProfileScreenState extends State<CoachProfileScreen> {
  final nameController = TextEditingController();
  final bioController = TextEditingController();
  final priceController = TextEditingController();
  final bankAccountController = TextEditingController();
  final user = FirebaseAuth.instance.currentUser;
  String expertiseType = 'Coach';
  String? profileImageUrl;
  bool isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .get();

    final data = doc.data();
    if (data == null) {
      return;
    }

    nameController.text = (data['name'] as String?) ?? '';
    bioController.text = (data['bio'] as String?) ?? '';
    priceController.text = '${data['monthlyPrice'] ?? ''}';
    bankAccountController.text = (data['bankAccountUsername'] as String?) ?? '';
    expertiseType = (data['expertiseType'] as String?) ?? 'Coach';
    profileImageUrl = (data['profileImageUrl'] as String?)?.trim();

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> uploadProfilePhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png'],
    );

    if (result == null || result.files.single.path == null) {
      return;
    }

    setState(() {
      isUploadingPhoto = true;
    });

    try {
      final file = File(result.files.single.path!);
      final fileName = result.files.single.name;
      final imageUrl = await CloudinaryUploadService.uploadFile(
        file,
        fileName: fileName,
        folder: 'gymate_profile_photos',
      );

      await FirebaseFirestore.instance.collection('users').doc(user!.uid).set({
        'profileImageUrl': imageUrl,
      }, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          profileImageUrl = imageUrl;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          isUploadingPhoto = false;
        });
      }
    }
  }

  Future<void> saveProfile() async {
    final parsedPrice = double.tryParse(priceController.text.trim()) ?? 0;

    await FirebaseFirestore.instance.collection('users').doc(user!.uid).set({
      'name': nameController.text.trim(),
      'bio': bioController.text.trim(),
      'expertiseType': expertiseType,
      'monthlyPrice': parsedPrice,
      'bankAccountUsername': bankAccountController.text.trim(),
      'profileImageUrl': profileImageUrl,
    }, SetOptions(merge: true));

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Profile saved')));
  }

  @override
  void dispose() {
    nameController.dispose();
    bioController.dispose();
    priceController.dispose();
    bankAccountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundColor: const Color(
                    0xFFD4AF6A,
                  ).withValues(alpha: 0.18),
                  backgroundImage:
                      profileImageUrl != null && profileImageUrl!.isNotEmpty
                      ? NetworkImage(profileImageUrl!)
                      : null,
                  child: profileImageUrl == null || profileImageUrl!.isEmpty
                      ? const Icon(
                          Icons.person_rounded,
                          size: 36,
                          color: Color(0xFFD4AF6A),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: isUploadingPhoto ? null : uploadProfilePhoto,
                  child: Text(
                    isUploadingPhoto ? 'Uploading photo...' : 'Change Photo',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: nameController,
            decoration: const InputDecoration(labelText: 'Display Name'),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: expertiseType,
            decoration: const InputDecoration(labelText: 'Service Type'),
            items: const [
              DropdownMenuItem(value: 'Coach', child: Text('Coach')),
              DropdownMenuItem(
                value: 'Nutrition Expert',
                child: Text('Nutrition Expert'),
              ),
            ],
            onChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                expertiseType = value;
              });
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: priceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monthly Price',
              prefixText: '\$ ',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: bankAccountController,
            decoration: const InputDecoration(
              labelText: 'Bank Account Username',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: bioController,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Bio'),
          ),
          const SizedBox(height: 24),
          ElevatedButton(onPressed: saveProfile, child: const Text('Save')),
        ],
      ),
    );
  }
}
