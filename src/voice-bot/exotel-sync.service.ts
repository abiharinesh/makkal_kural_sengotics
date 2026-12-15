import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';

const EXOTEL_TIMEOUT_MS = 30_000;

export interface SyncResult {
  synced: number;
  skipped: number;
  errors: number;
}

/**
 * Syncs phone numbers, AI voicebots, and interaction history from the Exotel REST API.
 */
@Injectable()
export class ExotelSyncService {
  private readonly logger = new Logger(ExotelSyncService.name);
  private readonly apiKey: string;
  private readonly apiToken: string;
  private readonly accountSid: string;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {
    this.apiKey = this.config.get<string>('EXOTEL_API_KEY', '');
    this.apiToken = this.config.get<string>('EXOTEL_API_TOKEN', '');
    this.accountSid = this.config.get<string>('EXOTEL_ACCOUNT_SID', this.apiKey);
  }

  private get isConfigured(): boolean {
    return !!(this.apiKey && this.apiToken);
  }

  private get authHeader(): string {
    return `Basic ${Buffer.from(`${this.apiKey}:${this.apiToken}`).toString('base64')}`;
  }

  private async exotelFetch(url: string): Promise<any> {
    if (!this.isConfigured) {
      throw new Error('Exotel API credentials not configured (EXOTEL_API_KEY / EXOTEL_API_TOKEN)');
    }

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), EXOTEL_TIMEOUT_MS);

    try {
      const response = await fetch(url, {
        headers: {
          Authorization: this.authHeader,
          Accept: 'application/json',
        },
        signal: controller.signal,
      });

      if (!response.ok) {
        const body = await response.text().catch(() => '');
        throw new Error(`Exotel API error: HTTP ${response.status} ${response.statusText} — ${body.slice(0, 200)}`);
      }

      return response.json();
    } finally {
      clearTimeout(timeout);
    }
  }

  private extractFlowId(voiceUrl?: string | null): string | null {
    if (!voiceUrl) return null;
    const m = String(voiceUrl).match(/(?:start_voice|start|flows?)\/(\d+)/i);
    return m ? m[1] : null;
  }

  private normalizePhoneE164(raw?: string | null): string {
    const digits = String(raw || '').replace(/\D/g, '');
    if (!digits) return '';
    if (digits.length === 10) return `+91${digits}`;
    if (digits.length === 11 && digits.startsWith('0')) return `+91${digits.slice(1)}`;
    if (String(raw).trim().startsWith('+')) return String(raw).trim();
    return `+${digits}`;
  }

  async syncPhoneNumbers(tenantId?: string): Promise<{ synced: number; total: number; applets_discovered: number }> {
    const urls = [
      `https://api.exotel.com/v2_beta/Accounts/${this.accountSid}/IncomingPhoneNumbers`,
      `https://api.exotel.com/v1/Accounts/${this.accountSid}/IncomingPhoneNumbers.json`,
      `https://api.in.exotel.com/v2_beta/Accounts/${this.accountSid}/IncomingPhoneNumbers`,
      `https://api.in.exotel.com/v1/Accounts/${this.accountSid}/IncomingPhoneNumbers.json`,
    ];
    let numbers: any[] = [];
    let lastErr: Error | null = null;
    for (const url of urls) {
      try {
        const data = await this.exotelFetch(url);
        const list =
          data?.incoming_phone_numbers ??
          data?.IncomingPhoneNumbers ??
          (data?.IncomingPhoneNumber ? [data.IncomingPhoneNumber] : []);
        if (Array.isArray(list) && list.length > 0) {
          numbers = list;
          break;
        }
      } catch (err) {
        lastErr = err as Error;
        this.logger.warn(`[SYNC-PHONES] ${url} failed: ${(err as Error).message}`);
      }
    }
    if (numbers.length === 0 && lastErr) throw lastErr;

    // Correlate trunk SIP DID (e.g. 01141185572) -> ExoPhone from recent Calls.json
    const didByPhone = new Map<string, string>();
    for (const callUrl of [
      `https://api.exotel.com/v1/Accounts/${this.accountSid}/Calls.json?PageSize=25`,
      `https://api.in.exotel.com/v1/Accounts/${this.accountSid}/Calls.json?PageSize=25`,
    ]) {
      try {
        const cData = await this.exotelFetch(callUrl);
        const calls = cData?.Calls ?? cData?.calls ?? [];
        if (Array.isArray(calls)) {
          for (const c of calls) {
            const pNorm = this.normalizePhoneE164(c.PhoneNumber || c.PhoneNumberSid);
            const trunkDid = String(c.To || '').trim();
            if (pNorm && trunkDid && trunkDid !== pNorm && !didByPhone.has(pNorm)) {
              didByPhone.set(pNorm, trunkDid);
            }
          }
          break;
        }
      } catch {
        // Optional enrichment
      }
    }

    let synced = 0;
    let appletsDiscovered = 0;
    for (const num of numbers) {
      const rawPhone = num.phone_number ?? num.PhoneNumber ?? num.Number ?? '';
      const phoneNumber = this.normalizePhoneE164(rawPhone);
      if (!phoneNumber) continue;
      const sid = num.sid ?? num.Sid ?? null;
      const friendlyName = num.friendly_name ?? num.FriendlyName ?? null;
      const voiceUrl = num.voice_url ?? num.VoiceUrl ?? null;
      const flowId = this.extractFlowId(voiceUrl);
      const sipDid = didByPhone.get(phoneNumber) ?? null;

      await this.prisma.exotelPhoneNumber.upsert({
        where: { phone_number: phoneNumber },
        create: {
          phone_number: phoneNumber,
          friendly_name: friendlyName,
          exotel_sid: sid,
          voice_url: voiceUrl,
          flow_id: flowId,
          sip_did: sipDid,
          tenant_id: tenantId ?? null,
          is_active: true,
        },
        update: {
          ...(friendlyName ? { friendly_name: friendlyName } : {}),
          ...(sid ? { exotel_sid: sid } : {}),
          ...(voiceUrl ? { voice_url: voiceUrl } : {}),
          ...(flowId ? { flow_id: flowId } : {}),
          ...(sipDid ? { sip_did: sipDid } : {}),
          updated_at: new Date(),
        },
      });
      synced++;

      if (flowId) {
        await this.prisma.exotelApplet.upsert({
          where: { flow_id: flowId },
          create: {
            flow_id: flowId,
            applet_name: friendlyName ? `Flow ${flowId} (${friendlyName})` : `App Bazaar Flow ${flowId}`,
            applet_type: 'voicebot',
            voice_url: voiceUrl,
            tenant_id: tenantId ?? null,
            description: `Discovered from ExoPhone ${phoneNumber}`,
            is_active: true,
          },
          update: {
            ...(voiceUrl ? { voice_url: voiceUrl } : {}),
            updated_at: new Date(),
          },
        });
        appletsDiscovered++;
      }
    }
    return { synced, total: numbers.length, applets_discovered: appletsDiscovered };
  }

  async syncBots(tenantId?: string): Promise<{ synced: number; total: number; source?: string }> {
    const statusUrls: Array<{ url: string; label: string }> = [
      {
        url: `https://voicebot.in.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/voicebots?status=active&limit=100`,
        label: 'active',
      },
      {
        url: `https://voicebot.in.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/voicebots?status=inactive&limit=100`,
        label: 'inactive',
      },
    ];
    const fallbackUrls = [
      `https://voicebot.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/voicebots?status=active&limit=100`,
      `https://voicebot.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/voicebots?status=inactive&limit=100`,
      `https://voicebot.in.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/bots`,
    ];

    const botsById = new Map<string, any>();
    let source = 'exotel_voicebot_v2';

    const collectFromUrl = async (url: string) => {
      try {
        const data = await this.exotelFetch(url);
        const list = Array.isArray(data?.response)
          ? data.response
          : data?.bots ?? data?.data ?? data?.Bots ?? [];
        if (Array.isArray(list)) {
          for (const item of list) {
            const id = String(item?.id ?? item?.bot_id ?? item?.BotId ?? '');
            if (id && !botsById.has(id)) {
              botsById.set(id, item);
            }
          }
        }
      } catch (err) {
        this.logger.warn(`[SYNC-BOTS] ${url} failed: ${(err as Error).message}`);
      }
    };

    for (const entry of statusUrls) {
      await collectFromUrl(entry.url);
    }
    if (botsById.size === 0) {
      for (const url of fallbackUrls) {
        await collectFromUrl(url);
      }
    }

    const bots = Array.from(botsById.values());
    const assistantCache = new Map<string, any>();

    let synced = 0;
    for (const bot of bots) {
      const botId = bot.id ?? bot.bot_id ?? bot.BotId ?? '';
      if (!botId) continue;
      const botName = bot.name ?? bot.bot_name ?? bot.BotName ?? 'Unknown Bot';
      const version = bot.stable_version ?? bot.latest_version ?? bot.version ?? bot.bot_version ?? null;
      const assistantId = bot.assistant_config?.id ? String(bot.assistant_config.id) : null;
      const supportedLanguages = Array.isArray(bot.supported_languages)
        ? bot.supported_languages.map((l: any) => String(l))
        : [];
      const webhookConfig = bot.webhook_config ?? null;
      const botIsActive = bot.status ? String(bot.status).toLowerCase() === 'active' : true;
      let assistantName: string | null = null;
      let description: string | null = bot.description ?? bot.assistant_config?.description ?? null;
      let toolsSnapshot: any = null;

      // Enrich bot with attached Assistant & Tool Server entries
      if (assistantId) {
        try {
          let aJson = assistantCache.get(assistantId);
          if (!aJson) {
            aJson = await this.exotelFetch(
              `https://voicebot.in.exotel.com/voicebot/api/v2/accounts/${this.accountSid}/assistants/${assistantId}`,
            );
            assistantCache.set(assistantId, aJson);
          }
          const aData = aJson?.response?.data ?? aJson?.data ?? {};
          assistantName = aData?.name ?? null;
          if (!description && aData?.description) description = String(aData.description);
          const agentTools = Array.isArray(aData?.agents)
            ? aData.agents.flatMap((ag: any) => [
                ...(Array.isArray(ag?.tools) ? ag.tools : []),
                ...(Array.isArray(ag?.mcp_tools) ? ag.mcp_tools : []),
              ])
            : [];
          const rawTools = [
            ...(Array.isArray(aData?.tools) ? aData.tools : []),
            ...(Array.isArray(aData?.mcp_tools) ? aData.mcp_tools : []),
            ...agentTools,
          ];
          const seenToolIds = new Set<string>();
          const compactTools: Array<{ id: string; name: string; tool_name: string; description: string }> = [];
          for (const t of rawTools) {
            const tid = String(t?.id || t?.name || '');
            if (!tid || seenToolIds.has(tid)) continue;
            seenToolIds.add(tid);
            compactTools.push({
              id: String(t?.id || ''),
              name: String(t?.name || ''),
              tool_name: String(t?.tool_name || ''),
              description: String(t?.description || '').slice(0, 200),
            });
          }
          if (compactTools.length > 0) toolsSnapshot = compactTools;
        } catch (err) {
          this.logger.warn(`[SYNC-BOTS] assistant fetch ${assistantId} skipped: ${(err as Error).message}`);
        }
      }

      const upsertedBot = await this.prisma.exotelBot.upsert({
        where: { bot_id: String(botId) },
        create: {
          bot_id: String(botId),
          bot_name: botName,
          bot_version: version,
          assistant_id: assistantId,
          assistant_name: assistantName,
          supported_languages: supportedLanguages,
          webhook_config: webhookConfig as any,
          tools_snapshot: toolsSnapshot as any,
          description,
          is_active: botIsActive,
        },
        update: {
          bot_name: botName,
          bot_version: version,
          is_active: botIsActive,
          ...(assistantId ? { assistant_id: assistantId } : {}),
          ...(assistantName ? { assistant_name: assistantName } : {}),
          ...(supportedLanguages.length > 0 ? { supported_languages: supportedLanguages } : {}),
          ...(webhookConfig ? { webhook_config: webhookConfig as any } : {}),
          ...(toolsSnapshot ? { tools_snapshot: toolsSnapshot as any } : {}),
          ...(description ? { description } : {}),
          updated_at: new Date(),
        },
      });

      // If tenant only has one active applet without a bot link yet, leave unforced or preserve existing link
      if (upsertedBot.flow_id) {
        await this.prisma.exotelApplet.updateMany({
          where: { flow_id: upsertedBot.flow_id },
          data: { bot_id: upsertedBot.id, ...(tenantId ? { tenant_id: tenantId } : {}) },
        });
      }
      synced++;
    }

    // Fallback: also discover any bots seen in incoming webhook interactions
    if (synced === 0) {
      source = 'webhook_interactions';
      const seen = await this.prisma.exotelInteraction.findMany({
        where: { bot_id: { not: null } },
        distinct: ['bot_id'],
        select: { bot_id: true, bot_name: true, bot_version: true },
      });
      for (const row of seen) {
        if (!row.bot_id) continue;
        await this.prisma.exotelBot.upsert({
          where: { bot_id: row.bot_id },
          create: {
            bot_id: row.bot_id,
            bot_name: row.bot_name || `Exotel Bot (${row.bot_id.slice(0, 8)})`,
            bot_version: row.bot_version,
            is_active: true,
          },
          update: {
            ...(row.bot_name ? { bot_name: row.bot_name } : {}),
            updated_at: new Date(),
          },
        });
        synced++;
      }
    }

    return { synced, total: bots.length || synced, source };
  }

  async syncAll(tenantId?: string) {
    const [phonesRes, botsRes] = await Promise.all([
      this.syncPhoneNumbers(tenantId).catch((e) => ({ synced: 0, total: 0, applets_discovered: 0, error: (e as Error).message })),
      this.syncBots(tenantId).catch((e) => ({ synced: 0, total: 0, source: 'error', error: (e as Error).message })),
    ]);
    return { phones: phonesRes, bots: botsRes };
  }

  async syncInteractionHistory(dateFrom?: Date, dateTo?: Date): Promise<SyncResult> {
    const from = dateFrom ?? new Date(Date.now() - 7 * 86400000);
    const to = dateTo ?? new Date();
    const result: SyncResult = { synced: 0, skipped: 0, errors: 0 };

    const fromStr = from.toISOString().split('T')[0];
    const toStr = to.toISOString().split('T')[0];
    const urls = [
      `https://api.in.exotel.com/v2/accounts/${this.accountSid}/call-details?from_date=${fromStr}&to_date=${toStr}&page_size=100`,
      `https://api.exotel.com/v2/accounts/${this.accountSid}/call-details?from_date=${fromStr}&to_date=${toStr}&page_size=100`,
      `https://api.in.exotel.com/v1/Accounts/${this.accountSid}/Calls.json?PageSize=100`,
    ];
    let data: any = null;
    let lastErr: Error | null = null;
    for (const url of urls) {
      try {
        data = await this.exotelFetch(url);
        break;
      } catch (err) {
        lastErr = err as Error;
        this.logger.warn(`[SYNC-CALLS] ${url} failed: ${(err as Error).message}`);
      }
    }
    if (!data && lastErr) throw lastErr;
    const items = data?.calls ?? data?.data ?? data?.interactions ?? data?.Calls ?? [];
    if (!Array.isArray(items)) return result;

    for (const item of items) {
      try {
        const interactionId =
          item.interaction_id ??
          item.id ??
          item.Sid ??
          item.call_sid ??
          `exotel-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;

        const existing = await this.prisma.exotelInteraction.findUnique({
          where: { interaction_id: String(interactionId) },
        });
        if (existing) {
          result.skipped++;
          continue;
        }

        const transcriptJson = this.extractTranscriptJson(item);
        const transcriptText = this.formatTranscriptText(transcriptJson, item);

        await this.prisma.exotelInteraction.create({
          data: {
            interaction_id: String(interactionId),
            bot_id: item.bot_id ? String(item.bot_id) : null,
            call_sid: item.call_sid ?? item.Sid ?? null,
            customer_number: item.customer_number ?? item.From ?? item.caller_number ?? null,
            bot_name: item.bot_name ?? null,
            bot_version: item.bot_version ?? null,
            started_at: item.started_at || item.StartTime ? new Date(item.started_at ?? item.StartTime) : new Date(),
            ended_at: item.ended_at || item.EndTime ? new Date(item.ended_at ?? item.EndTime) : null,
            duration_seconds: item.duration_seconds ?? item.Duration ?? null,
            audio_url: this.extractAudioUrl(item),
            transcript_json: transcriptJson,
            transcript_text: transcriptText || null,
            status: item.status ? String(item.status) : null,
            metadata: item,
          },
        });
        result.synced++;
      } catch (itemErr) {
        this.logger.error(`[SYNC] Failed to sync interaction: ${(itemErr as Error).message}`);
        result.errors++;
      }
    }
    return result;
  }

  async getAudioForInteraction(interactionId: string): Promise<{ buffer: Buffer; contentType: string }> {
    const interaction = await this.prisma.exotelInteraction.findUnique({
      where: { interaction_id: interactionId },
      select: { audio_url: true },
    });
    if (!interaction?.audio_url) {
      throw new Error(`Interaction ${interactionId} not found or has no audio`);
    }

    const headers: Record<string, string> = {};
    if (interaction.audio_url.includes('exotel') && this.isConfigured) {
      headers['Authorization'] = this.authHeader;
    }

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), EXOTEL_TIMEOUT_MS);

    try {
      const response = await fetch(interaction.audio_url, { headers, signal: controller.signal });
      if (!response.ok) throw new Error(`Audio fetch failed: HTTP ${response.status}`);
      const arrayBuffer = await response.arrayBuffer();
      let contentType = response.headers.get('content-type') || 'audio/mpeg';
      if (interaction.audio_url.endsWith('.wav')) contentType = 'audio/wav';
      return { buffer: Buffer.from(arrayBuffer), contentType };
    } finally {
      clearTimeout(timeout);
    }
  }

  async getDashboardStats() {
    const [totalInteractions, totalPhones, activeBots, activeAssignments, recentInteractions] =
      await Promise.all([
        this.prisma.exotelInteraction.count(),
        this.prisma.exotelPhoneNumber.count({ where: { is_active: true } }),
        this.prisma.exotelBot.count({ where: { is_active: true } }),
        this.prisma.exotelBotAssignment.count({ where: { is_active: true } }),
        this.prisma.exotelInteraction.count({
          where: { started_at: { gte: new Date(Date.now() - 30 * 86400000) } },
        }),
      ]);

    return {
      total_interactions: totalInteractions,
      interactions_last_30_days: recentInteractions,
      active_phone_numbers: totalPhones,
      active_bots: activeBots,
      active_assignments: activeAssignments,
    };
  }

  private extractAudioUrl(obj: any): string | null {
    if (!obj) return null;
    if (typeof obj === 'string') {
      if (
        obj.includes('recordings.exotel.com') ||
        (obj.startsWith('http') && (obj.endsWith('.mp3') || obj.endsWith('.wav')))
      ) {
        return obj;
      }
      return null;
    }
    if (typeof obj === 'object') {
      for (const key of Object.keys(obj)) {
        if (
          key.toLowerCase().includes('recording') ||
          key.toLowerCase().includes('audio') ||
          key.toLowerCase() === 'media_url'
        ) {
          if (typeof obj[key] === 'string' && obj[key].startsWith('http')) return obj[key];
        }
        const nested = this.extractAudioUrl(obj[key]);
        if (nested) return nested;
      }
    }
    return null;
  }

  private extractTranscriptJson(obj: any): any | null {
    for (const key of ['conversation_transcript', 'transcript', 'transcripts', 'messages', 'turns']) {
      if (obj?.[key]) return obj[key];
    }
    return null;
  }

  private formatTranscriptText(transcriptJson: any, item: any): string {
    if (Array.isArray(transcriptJson)) {
      return transcriptJson
        .map((t: any) =>
          typeof t === 'string'
            ? t
            : `${t.role || t.speaker || 'Speaker'}: ${t.content || t.text || t.message || ''}`,
        )
        .join('\n');
    }
    if (typeof transcriptJson === 'string') return transcriptJson;
    return item?.summary || '';
  }
}
