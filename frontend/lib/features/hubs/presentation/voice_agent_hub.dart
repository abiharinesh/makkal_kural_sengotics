import 'package:flutter/material.dart';

import 'package:makkal_kural/core/widgets/module_hub_scaffold.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/exotel_webhook_tab.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/voice_agent_logs_screen.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/voice_calls_screen.dart';

/// Voice & IVR operations.
///
/// "Voice Calls" and "IVR Logs" were two sidebar entries onto two views of the
/// same call. Nobody looks at one without the other.
class VoiceAgentHub extends StatelessWidget {
  final int initialIndex;

  const VoiceAgentHub({super.key, this.initialIndex = 0});

  @override
  Widget build(BuildContext context) {
    return ModuleHubScaffold(
      title: 'AI Voice Agent',
      subtitle: 'Recorded citizen calls and AI Voice Agent interaction logs',
      initialIndex: initialIndex,
      tabs: [
        HubTab(
          icon: Icons.call_rounded,
          label: 'Voice calls',
          builder: (_) => const VoiceCallsScreen(),
        ),
        HubTab(
          icon: Icons.receipt_long_rounded,
          label: 'Interaction logs',
          builder: (_) => const VoiceAgentLogsScreen(),
        ),
        HubTab(
          icon: Icons.webhook_rounded,
          label: 'Exotel webhooks',
          builder: (_) => const ExotelWebhookTab(),
        ),
      ],
    );
  }
}
