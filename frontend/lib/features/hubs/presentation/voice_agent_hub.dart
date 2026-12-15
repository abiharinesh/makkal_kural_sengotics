import 'package:flutter/material.dart';

import 'package:makkal_kural/features/modules/voice_agent/presentation/voice_agent_console_screen.dart';

/// Unified AI Voice Agent console hub.
class VoiceAgentHub extends StatelessWidget {
  final int initialIndex;

  const VoiceAgentHub({super.key, this.initialIndex = 0});

  @override
  Widget build(BuildContext context) {
    return VoiceAgentConsoleScreen(initialIndex: initialIndex);
  }
}
