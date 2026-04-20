import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'payment_request_screen.dart';

class CoachDetailsScreen extends StatelessWidget {
  const CoachDetailsScreen({
    super.key,
    required this.expertId,
    required this.name,
    required this.bio,
    required this.expertiseType,
    required this.monthlyPrice,
    required this.averageRating,
    required this.ratingCount,
    required this.clientCount,
    required this.isAssigned,
    required this.hasPendingRequest,
    required this.bankAccountUsername,
  });

  final String expertId;
  final String name;
  final String bio;
  final String expertiseType;
  final double monthlyPrice;
  final double averageRating;
  final int ratingCount;
  final int clientCount;
  final bool isAssigned;
  final bool hasPendingRequest;
  final String bankAccountUsername;

  Future<void> requestAssignment(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || isAssigned || hasPendingRequest) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentRequestScreen(
          expertId: expertId,
          expertName: name,
          expertiseType: expertiseType,
          monthlyPrice: monthlyPrice,
          bankAccountUsername: bankAccountUsername,
        ),
      ),
    );
  }

  Future<void> rateExpert(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !isAssigned) {
      return;
    }

    double selectedRating = 5;
    final rating = await showDialog<double>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Rate this expert'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'You can rate only assigned experts.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Slider(
                    value: selectedRating,
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: selectedRating.toStringAsFixed(0),
                    onChanged: (value) {
                      setDialogState(() {
                        selectedRating = value;
                      });
                    },
                  ),
                  Text('${selectedRating.toStringAsFixed(0)} / 5'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, selectedRating),
                  child: const Text('Submit'),
                ),
              ],
            );
          },
        );
      },
    );

    if (rating == null) {
      return;
    }

    final expertRef = FirebaseFirestore.instance
        .collection('users')
        .doc(expertId);
    await expertRef.collection('ratings').doc(user.uid).set({
      'userId': user.uid,
      'rating': rating,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final ratingsSnapshot = await expertRef.collection('ratings').get();
    final ratings = ratingsSnapshot.docs
        .map((doc) => (doc.data()['rating'] as num?)?.toDouble() ?? 0)
        .where((value) => value > 0)
        .toList();
    final average = ratings.isEmpty
        ? 0.0
        : ratings.reduce((a, b) => a + b) / ratings.length;

    await expertRef.set({
      'averageRating': average,
      'ratingCount': ratings.length,
    }, SetOptions(merge: true));

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Thanks for your rating')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF0D0D0D),
                  Color(0xFF161616),
                  Color(0xFF262018),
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
                  expertiseType,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  bio,
                  style: const TextStyle(color: Colors.white70, height: 1.4),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _StatChip(
                      label: '\$${monthlyPrice.toStringAsFixed(0)}/month',
                    ),
                    _StatChip(
                      label: '${averageRating.toStringAsFixed(1)} rating',
                    ),
                    _StatChip(label: '$clientCount clients'),
                    _StatChip(label: '$ratingCount reviews'),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Bank account username',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bankAccountUsername.trim().isEmpty
                      ? 'The expert has not added a payment username yet.'
                      : bankAccountUsername,
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: isAssigned || hasPendingRequest
                ? null
                : () => requestAssignment(context),
            child: Text(
              isAssigned
                  ? 'Already Assigned'
                  : hasPendingRequest
                  ? 'Request Pending'
                  : 'Request Assignment',
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: isAssigned ? () => rateExpert(context) : null,
            child: const Text('Rate This Expert'),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
