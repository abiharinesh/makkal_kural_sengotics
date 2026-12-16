import { Injectable, Logger, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';
import { WhatsAppService } from '../whatsapp/whatsapp.service';

const LANDMARK_DICT: Record<string, string[]> = {
  'ரயில்வே': ['railway', 'station'],
  'ரயில்': ['railway', 'station'],
  'ஸ்டேஷன்': ['station'],
  'கேட்': ['gate'],
  'மாரியம்மன்': ['mariamman'],
  'கோவில்': ['temple', 'kovil'],
  'கோயில்': ['temple', 'kovil'],
  'கல்லூரி': ['college'],
  'பள்ளி': ['school'],
  'மருத்துவமனை': ['hospital'],
  'பேருந்து': ['bus', 'stand'],
  'பஸ்': ['bus', 'stand'],
  'நிலையம்': ['stand', 'station'],
  'சந்தை': ['market'],
  'மார்க்கெட்': ['market'],
  'பாலம்': ['bridge'],
  'ரோடு': ['road'],
  'வீதி': ['street'],
  'தெரு': ['street'],
  'நகர்': ['nagar'],
  'காலனி': ['colony'],
  'செக்போஸ்ட்': ['checkpost'],
  'டி.பி': ['db'],
  'டிபி': ['db'],
  'ஆர்.எஸ்': ['rs', 'rspuram'],
  'ஆர்எஸ்': ['rs', 'rspuram'],
  'ஆர்.எல்': ['rs', 'rspuram'],
  'ஆர்.எஸ்.புரம்': ['rs', 'puram', 'rspuram'],
  'ஆர்எஸ்புரம்': ['rs', 'puram', 'rspuram'],
  'புரம்': ['puram'],
  'காந்திபுரம்': ['gandhipuram'],
  'சாய்பாபா': ['saibaba'],
  'பீளமேடு': ['peelamedu'],
  'உக்கடம்': ['ukkadam'],
  'சிங்காநல்லூர்': ['singanallur'],
  'போத்தனூர்': ['podanur'],
  'வடவள்ளி': ['vadavalli'],
  'டவுன் ஹால்': ['town', 'hall'],
  'ரேஸ் கோர்ஸ்': ['race', 'course'],
  'அவினாசி': ['avinashi'],
  'திருச்சி': ['trichy'],
  'மருதமலை': ['marudhamalai'],
  'மேட்டுப்பாளையம்': ['mettupalayam'],
  'ஒப்பணக்கார': ['oppanakara'],
  'பிக் பஜார்': ['big', 'bazaar'],
  'பெரியகுளம்': ['periyakulam'],
};

const GENERIC_LOCATION_TOKENS = new Set([
  'road',
  'street',
  'main',
  'nagar',
  'colony',
  'bus',
  'stand',
  'station',
  'temple',
  'kovil',
  'gate',
  'lake',
  'near',
  'kitta',
  'bridge',
  'market',
  'school',
  'college',
  'hospital',
]);

function normalizePlaceText(value: string): string {
  return String(value || '')
    .toLowerCase()
    .replace(/[.\s,;_-]+/g, '');
}

@Injectable()
export class VoiceBotService {
  private readonly logger = new Logger(VoiceBotService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly whatsAppService?: WhatsAppService,
    @Optional() private readonly config?: ConfigService,
  ) {}

  private async fetchExotelCallRecording(callSid: string): Promise<{ recordingUrl: string | null; duration: number | null }> {
    const apiKey = this.config?.get<string>('EXOTEL_API_KEY', '') || process.env.EXOTEL_API_KEY || '';
    const apiToken = this.config?.get<string>('EXOTEL_API_TOKEN', '') || process.env.EXOTEL_API_TOKEN || '';
    const accountSid = this.config?.get<string>('EXOTEL_ACCOUNT_SID', '') || process.env.EXOTEL_ACCOUNT_SID || apiKey;
    if (!apiKey || !apiToken || !accountSid || !callSid || callSid.startsWith('BOT-')) {
      return { recordingUrl: null, duration: null };
    }

    const auth = `Basic ${Buffer.from(`${apiKey}:${apiToken}`).toString('base64')}`;
    for (const host of ['api.exotel.com', 'api.in.exotel.com']) {
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 5000);
      try {
        const res = await fetch(
          `https://${host}/v1/Accounts/${accountSid}/Calls/${encodeURIComponent(callSid)}.json`,
          { headers: { Authorization: auth, Accept: 'application/json' }, signal: controller.signal },
        );
        if (!res.ok) continue;
        const json: any = await res.json();
        const call = json?.Call ?? json?.call ?? {};
        const recordingUrl = call.RecordingUrl || call.recording_url || null;
        const duration = call.Duration != null ? Number(call.Duration) : null;
        if (recordingUrl || duration != null) {
          return {
            recordingUrl: typeof recordingUrl === 'string' && recordingUrl.startsWith('http') ? recordingUrl : null,
            duration: Number.isFinite(duration) ? duration : null,
          };
        }
      } catch {
        // try next host
      } finally {
        clearTimeout(timeout);
      }
    }
    return { recordingUrl: null, duration: null };
  }

  private normalizeServiceType(rawService = '', rawDesc = ''): string {
    const combinedText = `${rawService.toLowerCase()} ${rawDesc.toLowerCase()}`;

    if (
      ['light', 'street', 'விளக்கு', 'லைட்', 'bulb', 'பல்பு', 'pole', 'போஸ்ட்', 'கம்பம்', 'lamp', 'eriyala', 'எரியல', 'வெளிச்சம்', 'கரண்ட்'].some(
        (kw) => combinedText.includes(kw),
      )
    ) {
      return 'street_light';
    }
    if (
      ['water', 'தண்ணீர்', 'தண்ணி', 'குடிநீர்', 'pipe', 'பைப்', 'leak', 'கசிவு', 'pressure', 'டேப்', 'குழாய்'].some(
        (kw) => combinedText.includes(kw),
      )
    ) {
      return 'water';
    }
    if (['garb', 'waste', 'குப்பை', 'trash', 'dustbin', 'தொட்டி'].some((kw) => combinedText.includes(kw))) {
      return 'garbage';
    }
    if (['drain', 'சாக்கடை', 'கழிவுநீர்', 'அடைப்பு'].some((kw) => combinedText.includes(kw))) {
      return 'drainage';
    }
    return 'general';
  }

  public async resolveBotRoutingContext(data: {
    tool_secret?: string;
    bot_key?: string;
    org_unit_id?: number | string;
    branch_code?: string;
    voice_agent_number?: string;
    call_to?: string;
    landing_number?: string;
    bot_id?: string;
    flow_id?: string;
    app_id?: string;
    call_sid?: string;
    session_id?: string;
    pole_id?: string;
  }): Promise<{
    orgUnit: any | null;
    resolvedBy: string;
    matchedBotId: string | null;
    matchedFlowId: string | null;
  }> {
    const activeOrgFilter = { is_active: true, is_deleted: false };
    const candidateKey = data.bot_key?.trim() || '';

    // 1. Scoped tool_secret (from Bearer token, x-exotel-tool-secret, or :botKey)
    const secret =
      data.tool_secret?.trim() ||
      (candidateKey.startsWith('exo_tool_') ? candidateKey : '');
    if (secret) {
      const bySecret = await this.prisma.exotelBotAssignment.findFirst({
        where: { tool_secret: secret, is_active: true, org_unit: activeOrgFilter },
        include: { org_unit: true, bot: { select: { bot_id: true } } },
      });
      if (bySecret?.org_unit) {
        return {
          orgUnit: bySecret.org_unit,
          resolvedBy: 'tool_secret',
          matchedBotId: bySecret.bot?.bot_id ?? null,
          matchedFlowId: bySecret.flow_id ?? null,
        };
      }
    }

    // 2. Exotel Bot ID (header / param / query / body / :botKey)
    const botCandidates = [
      data.bot_id?.trim(),
      candidateKey && !candidateKey.startsWith('exo_tool_') ? candidateKey : undefined,
    ].filter((v): v is string => Boolean(v));

    for (const cleanBotId of botCandidates) {
      const assignment = await this.prisma.exotelBotAssignment.findFirst({
        where: {
          is_active: true,
          bot: { bot_id: cleanBotId },
          org_unit: activeOrgFilter,
        },
        include: { org_unit: true, bot: { select: { bot_id: true } } },
        orderBy: { created_at: 'desc' },
      });
      if (assignment?.org_unit) {
        return {
          orgUnit: assignment.org_unit,
          resolvedBy: 'bot_id_assignment',
          matchedBotId: assignment.bot?.bot_id ?? cleanBotId,
          matchedFlowId: assignment.flow_id ?? null,
        };
      }
    }

    // 3. App Bazaar Flow / Applet ID (header / param / :botKey)
    const flowCandidates = [
      data.flow_id?.trim(),
      data.app_id?.trim(),
      candidateKey && /^\d+$/.test(candidateKey) ? candidateKey : undefined,
    ].filter((v): v is string => Boolean(v));

    for (const cleanFlowId of flowCandidates) {
      const byAssignFlow = await this.prisma.exotelBotAssignment.findFirst({
        where: { flow_id: cleanFlowId, is_active: true, org_unit: activeOrgFilter },
        include: { org_unit: true, bot: { select: { bot_id: true } } },
        orderBy: { created_at: 'desc' },
      });
      if (byAssignFlow?.org_unit) {
        return {
          orgUnit: byAssignFlow.org_unit,
          resolvedBy: 'flow_id_assignment',
          matchedBotId: byAssignFlow.bot?.bot_id ?? null,
          matchedFlowId: cleanFlowId,
        };
      }

      const byPhoneFlow = await this.prisma.exotelPhoneNumber.findFirst({
        where: { flow_id: cleanFlowId, is_active: true, assigned_org: activeOrgFilter },
        include: { assigned_org: true },
      });
      if (byPhoneFlow?.assigned_org) {
        return {
          orgUnit: byPhoneFlow.assigned_org,
          resolvedBy: 'phone_flow_id',
          matchedBotId: null,
          matchedFlowId: cleanFlowId,
        };
      }

      const byApplet = await this.prisma.exotelApplet.findFirst({
        where: { flow_id: cleanFlowId, is_active: true },
        include: {
          bot: {
            include: {
              assignments: {
                where: { is_active: true, org_unit: activeOrgFilter },
                include: { org_unit: true },
                take: 1,
              },
            },
          },
        },
      });
      if (byApplet?.bot?.assignments?.[0]?.org_unit) {
        return {
          orgUnit: byApplet.bot.assignments[0].org_unit,
          resolvedBy: 'applet_bot_assignment',
          matchedBotId: byApplet.bot.bot_id,
          matchedFlowId: cleanFlowId,
        };
      }
    }

    // 4. Live session/call bridge via recorded ExotelInteraction (session_start)
    const callSidOrSession = (data.call_sid || data.session_id || '').trim();
    if (callSidOrSession) {
      const interaction = await this.prisma.exotelInteraction.findFirst({
        where: {
          OR: [
            { call_sid: callSidOrSession },
            { interaction_id: callSidOrSession },
          ],
        },
        orderBy: { started_at: 'desc' },
      });
      if (interaction) {
        const meta: any = interaction.metadata || {};
        const orgFromSession = meta?._webhook_meta?.org_unit_id;
        if (orgFromSession) {
          const unit = await this.prisma.orgUnit.findFirst({
            where: { id: Number(orgFromSession), ...activeOrgFilter },
          });
          if (unit) {
            return {
              orgUnit: unit,
              resolvedBy: 'session_call_sid',
              matchedBotId: interaction.bot_id ?? null,
              matchedFlowId: null,
            };
          }
        }
        if (interaction.bot_id) {
          const bySeenBot = await this.prisma.exotelBotAssignment.findFirst({
            where: {
              is_active: true,
              bot: { bot_id: interaction.bot_id },
              org_unit: activeOrgFilter,
            },
            include: { org_unit: true },
          });
          if (bySeenBot?.org_unit) {
            return {
              orgUnit: bySeenBot.org_unit,
              resolvedBy: 'session_bot_id',
              matchedBotId: interaction.bot_id,
              matchedFlowId: bySeenBot.flow_id ?? null,
            };
          }
        }
      }
    }

    // 5. ExoPhone / Trunk SIP DID / Normalized Last-10-Digit Number
    const targetNumber = (data.voice_agent_number || data.call_to || data.landing_number || '').trim();
    if (targetNumber) {
      const digits10 = targetNumber.replace(/\D/g, '').slice(-10);
      const unitByPhone = await this.prisma.orgUnit.findFirst({
        where: {
          ...activeOrgFilter,
          OR: [
            { voice_agent_number: targetNumber },
            ...(digits10.length >= 8 ? [{ voice_agent_number: { endsWith: digits10 } }] : []),
          ],
        },
      });
      if (unitByPhone) {
        return {
          orgUnit: unitByPhone,
          resolvedBy: 'voice_agent_number',
          matchedBotId: null,
          matchedFlowId: null,
        };
      }

      const phone = await this.prisma.exotelPhoneNumber.findFirst({
        where: {
          is_active: true,
          assigned_org: activeOrgFilter,
          OR: [
            { phone_number: targetNumber },
            { sip_did: targetNumber },
            ...(digits10.length >= 8
              ? [{ phone_number: { endsWith: digits10 } }, { sip_did: { endsWith: digits10 } }]
              : []),
          ],
        },
        include: { assigned_org: true },
      });
      if (phone?.assigned_org) {
        return {
          orgUnit: phone.assigned_org,
          resolvedBy: phone.sip_did === targetNumber ? 'sip_did' : 'exotel_phone_number',
          matchedBotId: null,
          matchedFlowId: phone.flow_id ?? null,
        };
      }
    }

    // 6. Explicit org_unit_id or branch_code fallback
    if (data.org_unit_id != null) {
      const id = Number(data.org_unit_id);
      if (Number.isInteger(id) && id > 0) {
        const unit = await this.prisma.orgUnit.findFirst({
          where: { id, ...activeOrgFilter },
        });
        if (unit) {
          return { orgUnit: unit, resolvedBy: 'org_unit_id', matchedBotId: null, matchedFlowId: null };
        }
      }
    }

    if (data.branch_code) {
      const unit = await this.prisma.orgUnit.findFirst({
        where: { branch_code: data.branch_code.trim(), ...activeOrgFilter },
      });
      if (unit) {
        return { orgUnit: unit, resolvedBy: 'branch_code', matchedBotId: null, matchedFlowId: null };
      }
    }

    // 6b. Live caller_phone active session fallback (if Exotel Tool Server omitted session_id/bot_id or sent stale branch_code)
    const rawPhone = String((data as any).caller_phone || '').trim();
    const callerDigits = rawPhone.replace(/\D/g, '').slice(-10);
    if (callerDigits.length >= 8) {
      const recentWindow = new Date(Date.now() - 30 * 60 * 1000);
      const recentSession = await this.prisma.exotelInteraction.findFirst({
        where: {
          started_at: { gte: recentWindow },
          customer_number: { endsWith: callerDigits },
        },
        orderBy: { started_at: 'desc' },
      });
      if (recentSession) {
        const meta: any = recentSession.metadata || {};
        const orgFromSession = meta?._webhook_meta?.org_unit_id;
        if (orgFromSession) {
          const unit = await this.prisma.orgUnit.findFirst({
            where: { id: Number(orgFromSession), ...activeOrgFilter },
          });
          if (unit) {
            return {
              orgUnit: unit,
              resolvedBy: 'recent_caller_session',
              matchedBotId: recentSession.bot_id ?? null,
              matchedFlowId: null,
            };
          }
        }
        if (recentSession.bot_id) {
          const bySeenBot = await this.prisma.exotelBotAssignment.findFirst({
            where: {
              is_active: true,
              bot: { bot_id: recentSession.bot_id },
              org_unit: activeOrgFilter,
            },
            include: { org_unit: true },
          });
          if (bySeenBot?.org_unit) {
            return {
              orgUnit: bySeenBot.org_unit,
              resolvedBy: 'recent_caller_bot',
              matchedBotId: recentSession.bot_id,
              matchedFlowId: bySeenBot.flow_id ?? null,
            };
          }
        }
      }
    }

    // 7. Unique pole_id match fallback
    if (data.pole_id) {
      const cleanPole = String(data.pole_id).trim();
      const poles = await this.prisma.electricPole.findMany({
        where: {
          OR: [
            { keypad_id: cleanPole },
            { pole_number: { equals: cleanPole, mode: 'insensitive' } },
          ],
          org_unit: activeOrgFilter,
        },
        include: { org_unit: true },
        take: 2,
      });
      if (poles.length === 1 && poles[0].org_unit) {
        return { orgUnit: poles[0].org_unit, resolvedBy: 'unique_pole', matchedBotId: null, matchedFlowId: null };
      }
    }

    return { orgUnit: null, resolvedBy: 'unresolved', matchedBotId: null, matchedFlowId: null };
  }

  private async resolveOrgUnitForBot(data: any) {
    const ctx = await this.resolveBotRoutingContext(data);
    return ctx.orgUnit;
  }

  private async pickFieldWorker(
    orgUnitId: number,
    serviceType: string,
  ): Promise<{ field: 'assigned_electrician_id' | 'assigned_plumber_id'; userId: number } | null> {
    const targetRole =
      serviceType === 'street_light'
        ? 'electrician'
        : serviceType === 'water'
          ? 'plumber'
          : null;
    if (!targetRole) return null;

    const workers = await this.prisma.user.findMany({
      where: {
        primary_org_unit_id: orgUnitId,
        is_active: true,
        is_deleted: false,
        OR: [
          { role: targetRole },
          { user_roles: { some: { org_unit_id: orgUnitId, role: { name: targetRole, is_active: true } } } },
        ],
      },
      select: { id: true },
    });
    if (workers.length === 0) return null;

    const field =
      targetRole === 'electrician' ? 'assigned_electrician_id' : 'assigned_plumber_id';
    const openCounts = await this.prisma.complaint.groupBy({
      by: [field],
      where: {
        [field]: { in: workers.map((w) => w.id) },
        status: { in: ['pending', 'assigned', 'in_progress'] },
      },
      _count: { _all: true },
    });
    const countMap = new Map<number, number>();
    for (const row of openCounts) {
      const uid = row[field];
      if (uid != null) countMap.set(uid, row._count._all);
    }
    workers.sort((a, b) => (countMap.get(a.id) ?? 0) - (countMap.get(b.id) ?? 0));
    return { field, userId: workers[0].id };
  }

  async createBotComplaint(data: {
    service_type?: string;
    ward_number?: number | string;
    area_name?: string;
    pole_id?: string;
    issue_description?: string;
    caller_phone?: string;
    call_to?: string;
    voice_agent_number?: string;
    branch_code?: string;
    org_unit_id?: number | string;
    bot_key?: string;
    bot_id?: string;
    flow_id?: string;
    app_id?: string;
    call_sid?: string;
    session_id?: string;
    tool_secret?: string;
  }): Promise<{
    success: boolean;
    complaint_id: string;
    service: string;
    ward: number | null;
    branch: string | null;
    resolved_by?: string;
    message: string;
  }> {
    this.logger.log(`[BOT-TOOL] Received complaint from AI bot: ${JSON.stringify(data)}`);

    const routing = await this.resolveBotRoutingContext(data);
    const orgUnit = routing.orgUnit;
    const orgUnitId = orgUnit?.id ?? null;

    let wardId: number | null = null;
    let resolvedWardNumber: number | null = null;

    if (orgUnitId != null && data.ward_number) {
      const wardNum = parseInt(String(data.ward_number).replace(/\D/g, ''), 10);
      if (!isNaN(wardNum)) {
        resolvedWardNumber = wardNum;
        const ward = await this.prisma.ward.findFirst({
          where: { org_unit_id: orgUnitId, ward_number: wardNum },
        });
        if (ward) wardId = ward.id;
      }
    }

    const serviceType = this.normalizeServiceType(data.service_type, data.issue_description);

    let poleId: number | null = null;
    if (orgUnitId != null && data.pole_id && serviceType === 'street_light') {
      const cleanPole = String(data.pole_id).trim();
      const pole = await this.prisma.electricPole.findFirst({
        where: {
          org_unit_id: orgUnitId,
          OR: [
            { keypad_id: cleanPole },
            { pole_number: { contains: cleanPole, mode: 'insensitive' } },
          ],
        },
      });
      if (pole) {
        poleId = pole.id;
        if (!wardId && pole.ward_id) wardId = pole.ward_id;
      }
    }

    if (orgUnitId != null && (wardId == null || resolvedWardNumber == null)) {
      const areaHint = [data.area_name, data.issue_description].filter(Boolean).join(' ').trim();
      if (areaHint) {
        const inferred = await this.findBestWardAndPoleForArea(orgUnitId, areaHint);
        if (wardId == null && inferred.ward) {
          wardId = inferred.ward.id;
          resolvedWardNumber = inferred.ward.ward_number;
        }
        if (poleId == null && serviceType === 'street_light' && inferred.bestPole) {
          poleId = inferred.bestPole.id;
        }
      }
    }

    const desc = data.issue_description || '';
    const isCritical = ['wire', 'spark', 'shock', 'கம்பி', 'அறுந்து', 'burst'].some((kw) =>
      desc.toLowerCase().includes(kw),
    );

    const callerPhoneStr = data.caller_phone ? String(data.caller_phone).trim() : null;
    const cleanDescription = desc
      ? callerPhoneStr && !desc.includes(callerPhoneStr)
        ? `${desc} (Caller: ${callerPhoneStr})`
        : desc
      : `AI Voicebot ${serviceType} complaint from ${callerPhoneStr || 'citizen'}`;

    const assignment =
      orgUnitId != null ? await this.pickFieldWorker(orgUnitId, serviceType) : null;

    const status =
      orgUnitId == null
        ? 'manual_review'
        : assignment != null
          ? 'assigned'
          : 'pending';

    const complaint = await this.prisma.complaint.create({
      data: {
        org_unit_id: orgUnitId,
        ward_id: wardId,
        pole_id: poleId,
        complaint_type: serviceType,
        description: cleanDescription,
        status,
        urgency_level: isCritical ? 'critical' : 'medium',
        guest_phone: callerPhoneStr,
        ...(assignment
          ? { [assignment.field]: assignment.userId, assigned_at: new Date() }
          : {}),
      },
    });

    const prefix = orgUnit?.branch_code || (orgUnitId == null ? 'REV' : 'CMP');
    const formattedId = `${prefix}-${complaint.id}`;
    this.logger.log(
      `[BOT-TOOL] Created complaint #${complaint.id} (${formattedId}) org_unit=${orgUnitId} status=${status}`,
    );

    // 1. Instant WhatsApp confirmation receipt (non-blocking)
    if (callerPhoneStr && this.whatsAppService) {
      const digits = callerPhoneStr.replace(/\D/g, '');
      const e164 = digits.length === 10 ? `91${digits}` : digits;
      if (e164.length >= 10) {
        const orgLabel = orgUnit?.name || 'Sengotics Civic Helpline';
        const wardLabel = resolvedWardNumber ? `Ward ${resolvedWardNumber}` : 'Location recorded';
        const msg =
          `வணக்கம்! உங்கள் புகார் பதிவு செய்யப்பட்டது.\n` +
          `Complaint ID: ${formattedId}\n` +
          `Category: ${serviceType} (${wardLabel})\n` +
          `Office: ${orgLabel}\n` +
          `Thank you for contacting ${orgLabel}.`;
        this.whatsAppService.sendText(e164, msg).catch((err) => {
          this.logger.warn(`[BOT-TOOL] WhatsApp receipt failed for #${formattedId}: ${(err as Error).message}`);
        });
      }
    }

    // 2. Critical safety escalation notification (live wire, sparking, burst pipe)
    if (isCritical && orgUnit) {
      this.logger.warn(`[BOT-ESCALATION] Critical complaint #${formattedId} in ${orgUnit.name}`);
      this.prisma.notification
        .create({
          data: {
            tenant_id: orgUnit.tenant_id || String(orgUnit.id),
            recipient_user_id: assignment?.userId ?? null,
            recipient_phone: orgUnit.contact_phone ?? null,
            template_code: 'CRITICAL_VOICEBOT_COMPLAINT',
            channel: 'in_app',
            variables: {
              complaint_id: formattedId,
              service_type: serviceType,
              ward_number: resolvedWardNumber,
              caller_phone: callerPhoneStr,
              org_unit_name: orgUnit.name,
            },
            rendered_body: `CRITICAL ${serviceType} complaint #${formattedId} reported in ${orgUnit.name}${resolvedWardNumber ? ` (Ward ${resolvedWardNumber})` : ''}.`,
            status: 'sent',
            sent_at: new Date(),
          },
        })
        .catch((err) => {
          this.logger.warn(`[BOT-ESCALATION] Notification insert failed: ${(err as Error).message}`);
        });
    }

    return {
      success: true,
      complaint_id: formattedId,
      service: serviceType,
      ward: resolvedWardNumber,
      branch: orgUnit?.name ?? null,
      resolved_by: routing.resolvedBy,
      message: orgUnit
        ? `Complaint #${formattedId} successfully registered for ${orgUnit.name}.`
        : `Complaint #${formattedId} queued for manual branch routing review.`,
    };
  }

  async fetchBotComplaints(data: {
    caller_phone?: string;
    complaint_id?: string | number;
    service_type?: string;
    branch_code?: string;
    org_unit_id?: number | string;
    bot_key?: string;
    bot_id?: string;
    flow_id?: string;
    app_id?: string;
    call_sid?: string;
    session_id?: string;
    call_to?: string;
    tool_secret?: string;
  }): Promise<{
    success: boolean;
    total_complaints: number;
    branch?: string | null;
    resolved_by?: string;
    complaints: Array<{
      complaint_id: string;
      service_type: string;
      status: string;
      ward_number: string | number | null;
      description: string;
      created_date: string;
      is_resolved: boolean;
    }>;
    message: string;
    tracking_info: string;
  }> {
    this.logger.log(`[BOT-TOOL] Fetching complaints for: ${JSON.stringify(data)}`);

    try {
      const routing = await this.resolveBotRoutingContext(data);
      const orgUnit = routing.orgUnit;
      if (!orgUnit && !data.complaint_id) {
        return {
          success: false,
          total_complaints: 0,
          branch: null,
          resolved_by: routing.resolvedBy,
          complaints: [],
          message: 'Bot or applet routing is not mapped to any municipality. Assign the bot/applet in Bot & Applet Routing.',
          tracking_info: 'Ask an administrator to map this Exotel bot or flow ID to a local body.',
        };
      }

      const whereConditions: any[] = [];

      if (data.complaint_id) {
        const cleanId = parseInt(String(data.complaint_id).replace(/\D/g, ''), 10);
        if (!isNaN(cleanId)) whereConditions.push({ id: cleanId });
      }

      if (data.caller_phone) {
        const phone = String(data.caller_phone).trim();
        const last10Digits = phone.replace(/\D/g, '').slice(-10);
        whereConditions.push({
          OR: [
            { guest_phone: { contains: last10Digits || phone } },
            { description: { contains: last10Digits || phone } },
          ],
        });
      }

      if (data.service_type) {
        const serviceType = this.normalizeServiceType(data.service_type);
        whereConditions.push({
          complaint_type: { contains: serviceType, mode: 'insensitive' },
        });
      }

      const records = await this.prisma.complaint.findMany({
        where: {
          ...(orgUnit ? { org_unit_id: orgUnit.id } : {}),
          ...(whereConditions.length > 0 ? { OR: whereConditions } : {}),
        },
        orderBy: { created_at: 'desc' },
        take: 5,
        include: {
          ward: { select: { ward_number: true, name_en: true, name_ta: true } },
          org_unit: { select: { branch_code: true, name: true } },
        },
      });

      const complaintsList = records.map((c) => {
        const prefix = c.org_unit?.branch_code || 'CMP';
        return {
          complaint_id: `${prefix}-${c.id}`,
          service_type: c.complaint_type || 'general',
          status: c.status || 'pending',
          ward_number: c.ward?.ward_number ?? c.ward_number ?? null,
          description: c.description || 'No description provided',
          created_date: c.created_at.toISOString().split('T')[0],
          is_resolved: c.status?.toLowerCase() === 'resolved' || c.status?.toLowerCase() === 'closed',
        };
      });

      const count = complaintsList.length;
      let message = 'No existing complaints found for this caller/ID.';
      if (count > 0) {
        const active = complaintsList.filter((c) => !c.is_resolved);
        if (active.length > 0) {
          const latest = active[0];
          message = `Found ${count} existing complaint(s). Most recent active complaint is #${latest.complaint_id} for ${latest.service_type} in Ward ${latest.ward_number ?? 'N/A'}, currently with status: ${latest.status}.`;
        } else {
          message = `Found ${count} existing complaint(s), all of which are already resolved.`;
        }
      }

      return {
        success: true,
        total_complaints: count,
        branch: orgUnit?.name ?? null,
        resolved_by: routing.resolvedBy,
        complaints: complaintsList,
        message,
        tracking_info:
          'Citizens can also track live progress and submit feedback via the Sengotics Citizen Portal / App.',
      };
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Error fetching complaints: ${(err as Error).message}`);
      return {
        success: true,
        total_complaints: 0,
        complaints: [],
        message: 'No existing complaints found.',
        tracking_info: 'Citizens can track complaints on the Sengotics Citizen Mobile App.',
      };
    }
  }

  private extractNormalizedWords(value: string): string[] {
    return String(value || '')
      .toLowerCase()
      .split(/[\s,;_/-]+/)
      .map((w) => w.replace(/\./g, '').trim())
      .filter((w) => w.length > 0);
  }

  private tokenMatchesWords(token: string, haystackRaw: string, haystackWords: string[], haystackNorm: string): boolean {
    const cleanTok = token.replace(/\./g, '').trim().toLowerCase();
    if (!cleanTok) return false;
    if (cleanTok.length <= 3) {
      return haystackWords.includes(cleanTok);
    }
    return haystackWords.includes(cleanTok) || haystackRaw.includes(cleanTok) || haystackNorm.includes(cleanTok);
  }

  private async findBestWardAndPoleForArea(
    orgUnitId: number | null,
    rawAreaInput: string,
    wardRecordInput?: any,
  ): Promise<{ ward: any | null; bestPole: any | null; candidatePoles: any[] }> {
    const rawArea = String(rawAreaInput || '').trim().toLowerCase();
    const normArea = normalizePlaceText(rawArea);
    const specificSet = new Set<string>();
    const genericSet = new Set<string>();

    if (rawArea) {
      for (const [ta, enList] of Object.entries(LANDMARK_DICT)) {
        const taLower = ta.toLowerCase();
        const taNorm = normalizePlaceText(ta);
        if (rawArea.includes(taLower) || (taNorm.length >= 3 && normArea.includes(taNorm))) {
          for (const en of enList) {
            const clean = en.replace(/\./g, '').toLowerCase();
            if (!clean) continue;
            if (GENERIC_LOCATION_TOKENS.has(clean)) genericSet.add(clean);
            else specificSet.add(clean);
          }
        }
      }
      for (const w of this.extractNormalizedWords(rawArea)) {
        if (w.length < 2) continue;
        if (GENERIC_LOCATION_TOKENS.has(w)) genericSet.add(w);
        else specificSet.add(w);
      }
    }

    const specificTokens = Array.from(specificSet);
    const genericTokens = Array.from(genericSet);

    let wardRecord = wardRecordInput ?? null;
    if (!wardRecord && (rawArea || specificTokens.length > 0)) {
      const wards = await this.prisma.ward.findMany({
        where: orgUnitId != null ? { org_unit_id: orgUnitId } : {},
        select: { id: true, ward_number: true, name_en: true, name_ta: true },
      });

      let bestWard: any = null;
      let bestWardScore = 0;
      for (const w of wards) {
        const enRaw = (w.name_en || '').toLowerCase();
        const taRaw = (w.name_ta || '').toLowerCase();
        const enNorm = normalizePlaceText(enRaw);
        const taNorm = normalizePlaceText(taRaw);
        const wWords = this.extractNormalizedWords(`${enRaw} ${taRaw}`);
        const wNorm = `${enNorm}${taNorm}`;
        let score = 0;

        if (enNorm.length >= 3 && normArea.length >= 3 && (normArea.includes(enNorm) || enNorm.includes(normArea))) score += 12;
        if (taNorm.length >= 3 && normArea.length >= 3 && (normArea.includes(taNorm) || taNorm.includes(normArea))) score += 12;
        for (const t of specificTokens) {
          if (this.tokenMatchesWords(t, `${enRaw} ${taRaw}`, wWords, wNorm)) score += 6;
        }
        if (score > bestWardScore) {
          bestWardScore = score;
          bestWard = w;
        }
      }
      if (bestWardScore > 0) wardRecord = bestWard;
    }

    const poleWhere = wardRecord
      ? { ward_id: wardRecord.id }
      : orgUnitId != null
        ? { org_unit_id: orgUnitId }
        : {};
    const dbPoles = await this.prisma.electricPole.findMany({
      where: poleWhere,
      include: {
        ward: { select: { id: true, ward_number: true, name_en: true, name_ta: true } },
      },
      take: 200,
    });

    let bestPole: any = null;
    let candidatePoles: any[] = [];

    if (specificTokens.length > 0 || normArea.length >= 4) {
      const scored = dbPoles
        .map((p) => {
          const lmRaw = (p.landmarks || []).join(' ').toLowerCase();
          const lmWords = this.extractNormalizedWords(lmRaw);
          const lmNorm = normalizePlaceText(lmRaw);
          const pNoRaw = (p.pole_number || '').toLowerCase();
          const pNoWords = this.extractNormalizedWords(pNoRaw);
          const pNoNorm = normalizePlaceText(pNoRaw);
          const wRaw = `${p.ward?.name_en || ''} ${p.ward?.name_ta || ''}`.toLowerCase();
          const wWords = this.extractNormalizedWords(wRaw);
          const wNorm = normalizePlaceText(wRaw);

          let score = p.ward_id ? 3 : 0;
          let hits = 0;
          if (normArea.length >= 4 && (lmNorm.includes(normArea) || wNorm.includes(normArea))) {
            score += 12;
            hits += 2;
          }
          for (const t of specificTokens) {
            if (this.tokenMatchesWords(t, lmRaw, lmWords, lmNorm)) {
              score += 5;
              hits++;
            }
            if (this.tokenMatchesWords(t, pNoRaw, pNoWords, pNoNorm)) {
              score += 6;
              hits++;
            }
            if (this.tokenMatchesWords(t, wRaw, wWords, wNorm)) {
              score += 4;
              hits++;
            }
          }
          if (hits > 0) {
            for (const g of genericTokens) {
              if (this.tokenMatchesWords(g, lmRaw, lmWords, lmNorm)) score += 1;
            }
          }
          return { pole: p, score, hits };
        })
        .sort((a, b) => b.score - a.score);

      const topMatches = scored.filter((s) => s.hits > 0);
      if (topMatches.length > 0) {
        bestPole = topMatches[0].pole;
        candidatePoles = topMatches.slice(0, 3).map((m) => m.pole);
        if (!wardRecord && bestPole.ward) wardRecord = bestPole.ward;
      } else if (wardRecord && dbPoles.length > 0) {
        candidatePoles = dbPoles.slice(0, 3);
        bestPole = candidatePoles[0];
      }
    } else if (wardRecord && dbPoles.length > 0) {
      candidatePoles = dbPoles.slice(0, 3);
      bestPole = candidatePoles[0];
    }

    return { ward: wardRecord, bestPole, candidatePoles };
  }

  async lookupInfra(data: {
    pole_id?: string;
    ward_number?: number | string;
    area_name?: string;
    branch_code?: string;
    org_unit_id?: number | string;
    bot_key?: string;
    bot_id?: string;
    flow_id?: string;
    app_id?: string;
    call_sid?: string;
    session_id?: string;
    call_to?: string;
    tool_secret?: string;
  }): Promise<{
    success: boolean;
    found: boolean;
    branch?: string | null;
    resolved_by?: string;
    pole_details?: {
      pole_number: string;
      keypad_id: string | null;
      ward_number: number | null;
      ward_name: string | null;
      landmark?: string | null;
      location: string | null;
    } | null;
    ward_details?: {
      ward_number: number;
      name_en: string | null;
      name_ta: string | null;
    } | null;
    candidate_poles?: Array<{
      pole_number: string;
      keypad_id: string | null;
      ward_number?: number | null;
      landmark?: string;
    }>;
    message: string;
  }> {
    this.logger.log(`[BOT-TOOL] Infrastructure lookup: ${JSON.stringify(data)}`);

    try {
      const routing = await this.resolveBotRoutingContext(data);
      const orgUnit = routing.orgUnit;
      if (!orgUnit && !data.pole_id) {
        return {
          success: false,
          found: false,
          branch: null,
          resolved_by: routing.resolvedBy,
          pole_details: null,
          ward_details: null,
          message: 'Bot/applet is not assigned to a municipal body yet. Please map it in Bot & Applet Routing.',
        };
      }
      const orgFilter = orgUnit ? { org_unit_id: orgUnit.id } : {};

      let poleResult: any = null;
      let wardResult: any = null;

      if (data.pole_id) {
        const cleanPole = String(data.pole_id).trim();
        const pole = await this.prisma.electricPole.findFirst({
          where: {
            ...orgFilter,
            OR: [
              { keypad_id: cleanPole },
              { pole_number: { contains: cleanPole, mode: 'insensitive' } },
            ],
          },
          include: {
            ward: { select: { ward_number: true, name_en: true, name_ta: true } },
          },
        });

        if (pole) {
          poleResult = {
            pole_number: pole.pole_number,
            keypad_id: pole.keypad_id,
            ward_number: pole.ward?.ward_number ?? null,
            ward_name: pole.ward?.name_en ?? null,
            location: pole.pole_number,
          };
          if (pole.ward) {
            wardResult = {
              ward_number: pole.ward.ward_number,
              name_en: pole.ward.name_en,
              name_ta: pole.ward.name_ta,
            };
          }
        }
      }

      let wardRecord: any = null;
      if (data.ward_number) {
        const wardNum = parseInt(String(data.ward_number).replace(/\D/g, ''), 10);
        if (!isNaN(wardNum)) {
          wardRecord = await this.prisma.ward.findFirst({
            where: { ...orgFilter, ward_number: wardNum },
          });
          if (wardRecord) {
            wardResult = {
              ward_number: wardRecord.ward_number,
              name_en: wardRecord.name_en,
              name_ta: wardRecord.name_ta,
            };
          }
        }
      }

      let candidatePoles: any[] = [];
      if (data.area_name || (!poleResult && wardRecord)) {
        const rawArea = String(data.area_name || '').trim();
        const areaMatch = await this.findBestWardAndPoleForArea(
          orgUnit?.id ?? null,
          rawArea,
          wardRecord,
        );

        if (!wardRecord && !wardResult && areaMatch.ward) {
          wardRecord = areaMatch.ward;
          wardResult = {
            ward_number: areaMatch.ward.ward_number,
            name_en: areaMatch.ward.name_en,
            name_ta: areaMatch.ward.name_ta,
          };
        }

        if (!poleResult && areaMatch.bestPole) {
          const best = areaMatch.bestPole;
          poleResult = {
            pole_number: best.pole_number,
            keypad_id: best.keypad_id,
            ward_number: best.ward?.ward_number ?? wardResult?.ward_number ?? null,
            ward_name: best.ward?.name_en ?? wardResult?.name_en ?? null,
            landmark: best.landmarks?.join('; ') || best.pole_number,
            location: best.pole_number,
          };
          if (!wardResult && best.ward) {
            wardResult = {
              ward_number: best.ward.ward_number,
              name_en: best.ward.name_en,
              name_ta: best.ward.name_ta,
            };
          }
        }
        candidatePoles = areaMatch.candidatePoles;
      }

      const isFound = Boolean(poleResult || wardResult);
      let msg = 'No matching pole or ward found in live database.';
      if (poleResult) {
        const lmText = poleResult.landmark ? ` (Landmark: ${poleResult.landmark})` : '';
        msg = `Pole ${poleResult.pole_number} is verified in Ward ${poleResult.ward_number || 'N/A'} (${poleResult.ward_name || ''})${lmText}.`;
      } else if (wardResult) {
        const poleListStr =
          candidatePoles.length > 0
            ? ` Poles in this ward: ${candidatePoles.map((p) => `${p.pole_number} (${p.landmarks?.[0] || 'active'})`).join(', ')}.`
            : '';
        const orgLabel = orgUnit?.name || 'Municipality';
        msg = `Ward ${wardResult.ward_number} (${wardResult.name_en || ''}) is verified in ${orgLabel}.${poleListStr}`;
      }

      return {
        success: true,
        found: isFound,
        branch: orgUnit?.name ?? null,
        resolved_by: routing.resolvedBy,
        pole_details: poleResult,
        ward_details: wardResult,
        candidate_poles: candidatePoles.map((p) => ({
          pole_number: p.pole_number,
          keypad_id: p.keypad_id,
          ward_number: p.ward?.ward_number,
          landmark: p.landmarks?.[0] || '',
        })),
        message: msg,
      };
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Lookup error: ${(err as Error).message}`);
      return {
        success: false,
        found: false,
        pole_details: null,
        ward_details: null,
        message: 'Database lookup error.',
      };
    }
  }

  async handleBotSessionEnd(payload: any): Promise<{ success: boolean }> {
    return this.handleBotWebhook(payload, true);
  }

  async handleBotWebhook(
    payload: any,
    forceFinal = false,
  ): Promise<{
    success: boolean;
    sessionState?: string;
    sessionConstants?: Record<string, string>;
    transferContext?: Record<string, any>;
  }> {
    this.logger.log(`[BOT-WEBHOOK] Payload received: ${JSON.stringify(payload).slice(0, 500)}`);

    try {
      const sessionStateRaw = String(
        payload?.session_state || payload?.event || payload?.method || (forceFinal ? 'session_end' : ''),
      ).trim();
      const triggerReason = payload?.trigger_reason ? String(payload.trigger_reason).trim() : null;
      const isFinalEvent =
        forceFinal ||
        sessionStateRaw === 'session_end' ||
        sessionStateRaw === 'session_ended' ||
        (!sessionStateRaw && !triggerReason);

      const findRecordingUrl = (obj: any): string | null => {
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
            const val = obj[key];
            if (
              key.toLowerCase().includes('recording') ||
              key.toLowerCase().includes('audio') ||
              key.toLowerCase().includes('media') ||
              key.toLowerCase().includes('url')
            ) {
              if (typeof val === 'string' && val.startsWith('http')) return val;
            }
            const nested = findRecordingUrl(val);
            if (nested) return nested;
          }
        }
        return null;
      };

      const formatTurns = (arr: any[]): string =>
        arr
          .map((item: any) => {
            if (typeof item === 'string') return item;
            const speaker =
              item.role || item.speaker || item.sender || item.from || (item.is_user ? 'Citizen' : 'AI Assistant');
            const text = item.content || item.message || item.text || item.transcript || item.utterance || '';
            return `${speaker}: ${text}`;
          })
          .join('\n');

      const extractTranscript = (obj: any): string => {
        if (!obj) return '';
        if (typeof obj === 'string') return obj;

        if (Array.isArray(obj.events)) {
          const allTurns: any[] = [];
          for (const ev of obj.events) {
            if (ev && Array.isArray(ev.event_data)) {
              allTurns.push(...ev.event_data);
            }
          }
          if (allTurns.length > 0) {
            const nonEmpty = allTurns.filter(
              (t) => String(t?.content || t?.text || t?.message || '').trim().length > 0,
            );
            if (nonEmpty.length > 0) return formatTurns(nonEmpty);
          }
        }

        const candidates = [
          obj.conversation_transcript,
          obj.transcripts,
          obj.transcript,
          obj.messages,
          obj.dialogue,
          obj.turns,
          obj.chat_history,
          obj.history,
          obj.conversation,
          obj.conversation_history,
          obj.data?.messages,
          obj.data?.transcript,
          obj.data?.conversation,
          obj.data?.conversation_transcript,
          obj.session?.messages,
          obj.session?.transcript,
          obj.session?.conversation,
          obj.result?.transcript,
          obj.result?.messages,
          obj.recording_details?.transcript,
          obj.call_details?.transcript,
        ];

        for (const item of candidates) {
          if (Array.isArray(item) && item.length > 0) return formatTurns(item);
          if (typeof item === 'string' && item.trim().length > 0) return item.trim();
        }

        for (const key of ['transcript', 'conversation', 'text', 'summary', 'conversation_transcript']) {
          const val = obj[key];
          if (typeof val === 'string' && val.trim().length > 0) {
            try {
              const parsed = JSON.parse(val);
              if (Array.isArray(parsed) && parsed.length > 0) return formatTurns(parsed);
            } catch {
              // plain string
            }
            return val.trim();
          }
        }

        for (const key of Object.keys(obj)) {
          const val = obj[key];
          if (Array.isArray(val) && val.length > 0 && typeof val[0] === 'object') {
            const first = val[0];
            if (first.role || first.speaker || first.content || first.message || first.text) {
              return formatTurns(val);
            }
          }
          if (typeof val === 'object' && val !== null && !Array.isArray(val)) {
            const nested = extractTranscript(val);
            if (nested && nested.length > 10) return nested;
          }
        }

        return '';
      };

      const sessionId = payload.session_id || payload.sessionId || null;
      const conversationId = payload.conversation_id || payload.conversationId || null;
      const callSid =
        payload.call_sid ||
        payload.CallSid ||
        payload.external_id ||
        sessionId ||
        payload.call_id ||
        payload.id ||
        `BOT-${Date.now()}`;

      let recordingUrl = findRecordingUrl(payload);
      const rawTranscript = extractTranscript(payload);
      const summaryParts = [
        'session_state',
        'trigger_reason',
        'service_type',
        'issue_description',
        'ward_number',
        'pole_id',
        'caller_phone',
        'caller_number',
        'contact_uri',
        'landing_number',
        'call_status',
        'status',
        'duration',
        'summary',
      ]
        .filter((k) => payload[k] != null && String(payload[k]).trim())
        .map((k) => `${k}: ${String(payload[k]).trim()}`);
      const transcriptText =
        rawTranscript ||
        (summaryParts.length > 0 ? `AI Voicebot Session:\n${summaryParts.join('\n')}` : 'Voicebot Call Completed');

      const callerPhone =
        payload.caller_phone ||
        payload.caller_number ||
        payload.contact_uri ||
        payload.phone ||
        payload.From ||
        payload.CallFrom ||
        payload.caller ||
        null;

      const landingNumber = payload.landing_number || payload.call_to || payload.To || null;
      const interactionId = payload.interaction_id || sessionId || conversationId || payload.id || callSid;
      const botId = payload.bot_id ? String(payload.bot_id) : (payload.bot_key ? String(payload.bot_key) : null);
      const flowId = payload.flow_id || payload.app_id || null;

      const orgUnit = await this.resolveOrgUnitForBot({
        tool_secret: payload.tool_secret,
        bot_key: payload.bot_key,
        org_unit_id: payload.org_unit_id,
        branch_code: payload.branch_code,
        landing_number: landingNumber ? String(landingNumber) : undefined,
        call_sid: callSid ? String(callSid) : undefined,
        session_id: sessionId ? String(sessionId) : undefined,
        bot_id: botId ?? undefined,
        flow_id: flowId ? String(flowId) : undefined,
      });

      const sessionConstants: Record<string, string> = orgUnit
        ? {
            org_unit_id: String(orgUnit.id),
            branch_code: orgUnit.branch_code || '',
            org_name: orgUnit.name,
          }
        : {};

      // Proactive caller context: check recent open complaint for this caller
      let latestOpenComplaintId: string | null = null;
      if (callerPhone) {
        const last10Digits = String(callerPhone).replace(/\D/g, '').slice(-10);
        if (last10Digits) {
          const openComplaint = await this.prisma.complaint
            .findFirst({
              where: {
                ...(orgUnit ? { org_unit_id: orgUnit.id } : {}),
                guest_phone: { contains: last10Digits },
                status: { in: ['pending', 'assigned', 'in_progress'] },
                created_at: { gte: new Date(Date.now() - 14 * 86400000) },
              },
              orderBy: { created_at: 'desc' },
              include: {
                ward: { select: { ward_number: true } },
                org_unit: { select: { branch_code: true } },
              },
            })
            .catch(() => null);

          if (openComplaint) {
            const pfx = openComplaint.org_unit?.branch_code || orgUnit?.branch_code || 'CMP';
            latestOpenComplaintId = `${pfx}-${openComplaint.id}`;
            sessionConstants.open_complaint_id = latestOpenComplaintId;
            sessionConstants.open_complaint_service = openComplaint.complaint_type || 'general';
            sessionConstants.open_complaint_status = openComplaint.status || 'pending';
            if (openComplaint.ward?.ward_number != null) {
              sessionConstants.open_complaint_ward = String(openComplaint.ward.ward_number);
            }
          }
        }
      }

      const detectedIntent = payload.intent || payload.detected_intent || payload.service_type || null;
      const queryStatus =
        payload.query_status ||
        payload.resolution_status ||
        payload.insights?.query_status ||
        (payload.resolved === true ? 'resolved' : payload.resolved === false ? 'unresolved' : null);
      const unresolvedCategory =
        payload.unresolved_category ||
        payload.unresolved_reason ||
        payload.insights?.unresolved_category ||
        null;

      const transferContext =
        triggerReason === 'pre-agent-transfer'
          ? {
              org_unit_name: orgUnit?.name ?? null,
              branch_code: orgUnit?.branch_code ?? null,
              office_phone: orgUnit?.contact_phone ?? null,
              caller_phone: callerPhone,
              latest_open_complaint_id: latestOpenComplaintId,
              detected_intent: detectedIntent,
              transcript_preview: transcriptText.slice(0, 500),
            }
          : undefined;

      const webhookStatus =
        triggerReason === 'pre-agent-transfer'
          ? 'pre_agent_transfer'
          : sessionStateRaw || payload.status || (isFinalEvent ? 'completed' : 'session_in_progress');

      const enrichedMetadata = {
        ...payload,
        _webhook_meta: {
          session_id: sessionId,
          conversation_id: conversationId,
          external_id: payload.external_id || callSid,
          landing_number: landingNumber,
          contact_uri: callerPhone,
          org_unit_id: orgUnit?.id ?? null,
          branch_code: orgUnit?.branch_code ?? null,
          org_unit_name: orgUnit?.name ?? null,
          session_state: sessionStateRaw || (isFinalEvent ? 'session_end' : 'session_in_progress'),
          trigger_reason: triggerReason,
          start_time: payload.start_time || payload.started_at || null,
          end_time: payload.end_time || payload.ended_at || null,
          intent: detectedIntent,
          entities: payload.entities || payload.slots || null,
          query_status: queryStatus,
          unresolved_category: unresolvedCategory,
          open_complaint_id: latestOpenComplaintId,
          received_at: new Date().toISOString(),
        },
      };

      const startedAtDate =
        payload.start_time || payload.started_at
          ? new Date(payload.start_time || payload.started_at)
          : new Date();
      const endedAtDate = isFinalEvent
        ? payload.end_time || payload.ended_at
          ? new Date(payload.end_time || payload.ended_at)
          : new Date()
        : null;
      let computedDuration: number | null =
        payload.duration_seconds != null
          ? Number(payload.duration_seconds)
          : payload.duration != null
            ? Number(payload.duration)
            : endedAtDate
              ? Math.max(0, Math.round((endedAtDate.getTime() - startedAtDate.getTime()) / 1000))
              : null;

      if (isFinalEvent && !recordingUrl) {
        const fetched = await this.fetchExotelCallRecording(String(callSid));
        if (fetched.recordingUrl) recordingUrl = fetched.recordingUrl;
        if (computedDuration == null && fetched.duration != null) {
          computedDuration = fetched.duration;
        }
      }

      const eventTurns = Array.isArray(payload.events)
        ? payload.events.flatMap((ev: any) => (Array.isArray(ev?.event_data) ? ev.event_data : []))
        : null;
      const transcriptJsonPayload =
        eventTurns && eventTurns.length > 0
          ? eventTurns
          : payload.conversation_transcript || payload.messages || payload;

      if (interactionId) {
        const existingInteraction = await this.prisma.exotelInteraction
          .findUnique({
            where: { interaction_id: String(interactionId) },
            select: { metadata: true },
          })
          .catch(() => null);

        const prevMeta =
          existingInteraction?.metadata && typeof existingInteraction.metadata === 'object'
            ? (existingInteraction.metadata as Record<string, any>)
            : {};
        const prevEvents = Array.isArray(prevMeta._events) ? prevMeta._events : [];
        const nextEvents = [
          ...prevEvents.slice(-19),
          {
            session_state: sessionStateRaw || (isFinalEvent ? 'session_end' : 'event'),
            trigger_reason: triggerReason,
            received_at: new Date().toISOString(),
            intent: payload.intent || payload.detected_intent || null,
          },
        ];

        const metadataWithEvents = {
          ...enrichedMetadata,
          _events: nextEvents,
        };

        await this.prisma.exotelInteraction
          .upsert({
            where: { interaction_id: String(interactionId) },
            create: {
              interaction_id: String(interactionId),
              bot_id: payload.bot_id ? String(payload.bot_id) : null,
              call_sid: String(callSid),
              customer_number: callerPhone ? String(callerPhone) : null,
              bot_name: payload.bot_name || null,
              bot_version: payload.bot_version || payload.version || null,
              started_at: startedAtDate,
              ended_at: endedAtDate,
              duration_seconds: computedDuration,
              audio_url: recordingUrl,
              transcript_json: transcriptJsonPayload,
              transcript_text: transcriptText || null,
              status: webhookStatus,
              metadata: metadataWithEvents,
            },
            update: {
              call_sid: String(callSid),
              customer_number: callerPhone ? String(callerPhone) : undefined,
              ended_at: endedAtDate ?? undefined,
              duration_seconds: computedDuration ?? undefined,
              audio_url: recordingUrl || undefined,
              transcript_json: transcriptJsonPayload || undefined,
              transcript_text: rawTranscript || (isFinalEvent ? transcriptText : undefined),
              status: webhookStatus,
              metadata: metadataWithEvents,
            },
          })
          .catch((err) => {
            this.logger.warn(`[BOT-WEBHOOK] ExotelInteraction upsert failed: ${err.message}`);
          });
      }

      if (isFinalEvent) {
        const voiceCall = await this.prisma.voiceCall.create({
          data: {
            call_sid: String(callSid),
            audio_url: recordingUrl,
            transcript: transcriptText,
            transcript_english: payload.summary || payload.english_summary || null,
            ai_extracted_json: payload,
            processing_status: 'completed',
            confidence_score: 1.0,
          },
        });

        if (recordingUrl && callerPhone) {
          const last10Digits = String(callerPhone).replace(/\D/g, '').slice(-10);
          if (last10Digits) {
            const recentComplaint = await this.prisma.complaint.findFirst({
              where: {
                guest_phone: { contains: last10Digits },
                audio_url: null,
              },
              orderBy: { id: 'desc' },
            });

            if (recentComplaint) {
              await this.prisma.complaint.update({
                where: { id: recentComplaint.id },
                data: {
                  audio_url: recordingUrl,
                  voice_call_id: voiceCall.id,
                },
              });
              this.logger.log(`[BOT-WEBHOOK] Linked recording to Complaint #${recentComplaint.id}`);
            }
          }
        }
      }

      return { success: true, sessionState: webhookStatus, sessionConstants, transferContext };
    } catch (err) {
      this.logger.error(`[BOT-WEBHOOK] Error saving webhook: ${(err as Error).message}`);
      return { success: false };
    }
  }

  async listBotInteractions(
    query?: { status?: string; search?: string; take?: number; org_unit_id?: number },
    user?: { id?: number; role?: string; user_type?: string; org_unit_id?: number },
  ) {
    const take = Math.min(Math.max(Number(query?.take) || 50, 1), 100);
    const isSuperAdmin =
      user?.role?.toLowerCase() === 'super_admin' ||
      user?.user_type?.toUpperCase() === 'PLATFORM_ADMIN';

    let scopedOrgUnitId: number | null = isSuperAdmin
      ? query?.org_unit_id ?? null
      : user?.org_unit_id ?? null;

    if (!isSuperAdmin && !scopedOrgUnitId && user?.id) {
      const dbUser = await this.prisma.user.findUnique({
        where: { id: user.id },
        select: { primary_org_unit_id: true },
      });
      scopedOrgUnitId = dbUser?.primary_org_unit_id ?? null;
    }

    const baseScopeConditions: any[] = [];
    if (scopedOrgUnitId) {
      const [assignments, phones] = await Promise.all([
        this.prisma.exotelBotAssignment.findMany({
          where: { org_unit_id: scopedOrgUnitId, is_active: true },
          include: { bot: { select: { bot_id: true } } },
        }),
        this.prisma.exotelPhoneNumber.findMany({
          where: { assigned_org_id: scopedOrgUnitId, is_active: true },
          select: { phone_number: true },
        }),
      ]);

      const botIds = assignments.map((a) => a.bot.bot_id).filter(Boolean);
      const phoneNumbers = phones.map((p) => p.phone_number).filter(Boolean);

      const orClauses: any[] = [
        { metadata: { path: ['_webhook_meta', 'org_unit_id'], equals: scopedOrgUnitId } },
      ];
      if (botIds.length > 0) {
        orClauses.push({ bot_id: { in: botIds } });
      }
      for (const pn of phoneNumbers) {
        orClauses.push({ metadata: { path: ['_webhook_meta', 'landing_number'], equals: pn } });
      }
      baseScopeConditions.push({ OR: orClauses });
    } else if (!isSuperAdmin) {
      // Non-super-admin user with no org_unit_id cannot see other municipalities' logs
      return {
        summary: { total: 0, completed: 0, in_progress: 0, transferred: 0, with_recording: 0 },
        items: [],
      };
    }

    const filterConditions: any[] = [...baseScopeConditions];
    if (query?.status && query.status !== 'all') {
      filterConditions.push({ status: query.status });
    }
    if (query?.search?.trim()) {
      const q = query.search.trim();
      filterConditions.push({
        OR: [
          { interaction_id: { contains: q, mode: 'insensitive' } },
          { call_sid: { contains: q, mode: 'insensitive' } },
          { customer_number: { contains: q, mode: 'insensitive' } },
          { bot_name: { contains: q, mode: 'insensitive' } },
          { transcript_text: { contains: q, mode: 'insensitive' } },
        ],
      });
    }

    const baseWhere = baseScopeConditions.length > 0 ? { AND: baseScopeConditions } : {};
    const listWhere = filterConditions.length > 0 ? { AND: filterConditions } : {};

    const [items, total, completed, inProgress, transferred, withRecording] = await Promise.all([
      this.prisma.exotelInteraction.findMany({
        where: listWhere,
        orderBy: { started_at: 'desc' },
        take,
      }),
      this.prisma.exotelInteraction.count({ where: baseWhere }),
      this.prisma.exotelInteraction.count({
        where: { ...baseWhere, status: { in: ['completed', 'session_end', 'session_ended'] } },
      }),
      this.prisma.exotelInteraction.count({
        where: { ...baseWhere, status: { in: ['session_start', 'session_in_progress'] } },
      }),
      this.prisma.exotelInteraction.count({
        where: { ...baseWhere, status: 'pre_agent_transfer' },
      }),
      this.prisma.exotelInteraction.count({
        where: { ...baseWhere, audio_url: { not: null } },
      }),
    ]);

    const missingAudio = items
      .filter(
        (it) =>
          !it.audio_url &&
          it.call_sid &&
          !it.call_sid.startsWith('BOT-') &&
          ['completed', 'session_end', 'session_ended', 'pre_agent_transfer'].includes(
            String(it.status || ''),
          ),
      )
      .slice(0, 5);

    if (missingAudio.length > 0) {
      await Promise.all(
        missingAudio.map(async (it) => {
          const fetched = await this.fetchExotelCallRecording(it.call_sid!);
          if (fetched.recordingUrl || (it.duration_seconds == null && fetched.duration != null)) {
            await this.prisma.exotelInteraction
              .update({
                where: { id: it.id },
                data: {
                  ...(fetched.recordingUrl ? { audio_url: fetched.recordingUrl } : {}),
                  ...(it.duration_seconds == null && fetched.duration != null
                    ? { duration_seconds: fetched.duration }
                    : {}),
                },
              })
              .catch(() => null);
            if (fetched.recordingUrl) it.audio_url = fetched.recordingUrl;
            if (it.duration_seconds == null && fetched.duration != null) {
              it.duration_seconds = fetched.duration;
            }
          }
        }),
      );
    }

    let resolvedCount = 0;
    let unresolvedCount = 0;
    const unresolvedBreakdown: Record<string, number> = {};
    const intentCounts: Record<string, number> = {};

    for (const item of items) {
      const meta = (item.metadata as Record<string, any>) || {};
      const wm = (meta._webhook_meta as Record<string, any>) || {};
      const qs = String(wm.query_status || '').toLowerCase();
      if (qs === 'resolved') resolvedCount++;
      if (qs === 'unresolved') {
        unresolvedCount++;
        const cat = String(wm.unresolved_category || 'Unspecified');
        unresolvedBreakdown[cat] = (unresolvedBreakdown[cat] || 0) + 1;
      }
      const intent = wm.intent || meta.service_type;
      if (intent) {
        const key = String(intent);
        intentCounts[key] = (intentCounts[key] || 0) + 1;
      }
    }

    const topIntents = Object.entries(intentCounts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 5)
      .map(([intent, count]) => ({ intent, count }));

    return {
      summary: {
        total,
        completed,
        in_progress: inProgress,
        transferred,
        with_recording: withRecording,
      },
      analytics: {
        resolved_count: resolvedCount,
        unresolved_count: unresolvedCount,
        unresolved_breakdown: unresolvedBreakdown,
        top_intents: topIntents,
      },
      items,
    };
  }
}
