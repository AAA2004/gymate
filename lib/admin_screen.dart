import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'login_screen.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) {
      return;
    }

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => LoginScreen()),
      (route) => false,
    );
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getUsersByRole(String role) {
    return FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: role)
        .snapshots();
  }

  Future<void> promoteToCoach(BuildContext context, String userId) async {
    await FirebaseFirestore.instance.collection('users').doc(userId).update({
      'role': 'coach',
    });

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('User promoted to coach')));
  }

  Widget buildSection({
    required BuildContext context,
    required String title,
    required Stream<QuerySnapshot<Map<String, dynamic>>> stream,
    bool canPromote = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No records found'),
                ),
              );
            }

            return Column(
              children: snapshot.data!.docs.map((doc) {
                final data = doc.data();
                final email = (data['email'] as String?)?.trim() ?? 'No email';
                final selectedCoachId = data['selectedCoachId'] as String?;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    title: Text(email),
                    subtitle: Text(
                      selectedCoachId != null
                          ? 'Selected coach: $selectedCoachId'
                          : 'No selected coach',
                    ),
                    trailing: canPromote
                        ? ElevatedButton(
                            onPressed: () => promoteToCoach(context, doc.id),
                            child: const Text('Promote'),
                          )
                        : null,
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => logout(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          buildSection(
            context: context,
            title: 'All Users',
            stream: getUsersByRole('user'),
            canPromote: true,
          ),
          const SizedBox(height: 24),
          buildSection(
            context: context,
            title: 'All Coaches',
            stream: getUsersByRole('coach'),
          ),
        ],
      ),
    );
  }
}
