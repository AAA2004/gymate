import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'cloudinary_upload_service.dart';

class PaymentRequestScreen extends StatefulWidget {
  const PaymentRequestScreen({
    super.key,
    required this.expertId,
    required this.expertName,
    required this.expertiseType,
    required this.monthlyPrice,
    required this.bankAccountUsername,
  });

  final String expertId;
  final String expertName;
  final String expertiseType;
  final double monthlyPrice;
  final String bankAccountUsername;

  @override
  State<PaymentRequestScreen> createState() => _PaymentRequestScreenState();
}

class _PaymentRequestScreenState extends State<PaymentRequestScreen> {
  String? selectedProofPath;
  String? selectedProofName;
  bool isSubmitting = false;

  Future<void> pickScreenshot() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png'],
    );

    if (result == null || result.files.single.path == null) {
      return;
    }

    setState(() {
      selectedProofPath = result.files.single.path!;
      selectedProofName = result.files.single.name;
    });
  }

  Future<void> submitRequest() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || selectedProofPath == null) {
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final userData = userDoc.data() ?? {};
      final userName = (userData['name'] as String?)?.trim().isNotEmpty == true
          ? userData['name'] as String
          : (userData['email'] as String? ?? 'Client');

      final proofUrl = await CloudinaryUploadService.uploadFile(
        File(selectedProofPath!),
        fileName:
            selectedProofName ??
            'payment_proof_${DateTime.now().millisecondsSinceEpoch}.jpg',
        folder: 'gymate_payment_proofs',
      );

      await FirebaseFirestore.instance
          .collection('service_requests')
          .doc('${currentUser.uid}_${widget.expertId}')
          .set({
            'userId': currentUser.uid,
            'expertId': widget.expertId,
            'status': 'pending',
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'paymentSubmittedAt': FieldValue.serverTimestamp(),
            'userName': userName,
            'userEmail': currentUser.email,
            'expertName': widget.expertName,
            'expertType': widget.expertiseType,
            'bankAccountUsername': widget.bankAccountUsername,
            'monthlyPrice': widget.monthlyPrice,
            'paymentProofUrl': proofUrl,
            'paymentProofFileName': selectedProofName,
            'acceptedAt': FieldValue.delete(),
            'subscriptionEndsAt': FieldValue.delete(),
            'expiredAt': FieldValue.delete(),
          }, SetOptions(merge: true));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Payment proof sent to ${widget.expertName}')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send payment proof: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasProof = selectedProofPath != null;

    return Scaffold(
      appBar: AppBar(title: Text('Pay ${widget.expertName}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF0D0D0D),
                  Color(0xFF171717),
                  Color(0xFF25201A),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: const Color(0xFFD4AF6A).withValues(alpha: 0.14),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.expertiseType,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.expertName,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  'Send the monthly payment to this bank account username, then upload a screenshot so the coach can review your request.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 18),
                _InfoLine(
                  label: 'Bank account username',
                  value: widget.bankAccountUsername.trim().isEmpty
                      ? 'The coach has not added it yet.'
                      : widget.bankAccountUsername,
                ),
                const SizedBox(height: 12),
                _InfoLine(
                  label: 'Monthly price',
                  value: '\$${widget.monthlyPrice.toStringAsFixed(0)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment screenshot',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hasProof
                        ? selectedProofName ?? 'Selected screenshot'
                        : 'Upload the transfer screenshot before sending your request.',
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: isSubmitting ? null : pickScreenshot,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      hasProof ? 'Change Screenshot' : 'Choose Screenshot',
                    ),
                  ),
                  if (hasProof) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.file(
                        File(selectedProofPath!),
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed:
                isSubmitting ||
                    !hasProof ||
                    widget.bankAccountUsername.trim().isEmpty
                ? null
                : submitRequest,
            child: Text(isSubmitting ? 'Sending...' : 'Send Request'),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}
