import { Controller, Get, NotFoundException, Param, ParseIntPipe, Query, Req, Res, UseGuards } from '@nestjs/common';
import type { Response } from 'express';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.service';
import { ExotelSyncService } from './exotel-sync.service';

/**
 * Endpoints for the AI Voice Agent hub (`/api/voice-agent-operations/*`):
 * - `GET /api/voice-agent-operations/summary`
 * - `GET /api/voice-agent-operations/voice-calls`
 * - `GET /api/voice-agent-operations/voice-calls/:id`
 * - `GET /api/voice-agent-operations/calls`
 */
@UseGuards(JwtAuthGuard)
@Controller('api/voice-agent-operations')
export class VoiceAgentOperationsController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly exotelSync: ExotelSyncService,
  ) {}

  @Get('exotel-audio/:interactionId')
  async streamExotelAudio(
    @Param('interactionId') interactionId: string,
    @Res() res: Response,
  ) {
    const { buffer, contentType } = await this.exotelSync.getAudioForInteraction(interactionId);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Content-Length', buffer.length);
    res.setHeader('Accept-Ranges', 'none');
    res.setHeader('Cache-Control', 'private, max-age=3600');
    res.send(buffer);
  }

  private async resolveScopedOrgUnitId(user: any): Promise<number | null> {
    const isSuperAdmin =
      user?.role?.toLowerCase() === 'super_admin' ||
      user?.user_type?.toUpperCase() === 'PLATFORM_ADMIN';
    if (isSuperAdmin) return null;

    if (user?.org_unit_id) return Number(user.org_unit_id);
    if (user?.id) {
      const dbUser = await this.prisma.user.findUnique({
        where: { id: user.id },
        select: { primary_org_unit_id: true },
      });
      return dbUser?.primary_org_unit_id ?? null;
    }
    return null;
  }

  @Get('summary')
  async getSummary(@Req() req: any) {
    const orgUnitId = await this.resolveScopedOrgUnitId(req.user);
    const complaintScope = orgUnitId ? { complaints: { some: { org_unit_id: orgUnitId } } } : {};
    const thirtyDaysAgo = new Date(Date.now() - 30 * 86400000);

    const [
      totalCalls,
      callsLast30Days,
      complaintsRaised,
      failedProcessing,
      transcribed,
      confidenceAgg,
    ] = await Promise.all([
      this.prisma.voiceCall.count({ where: complaintScope }),
      this.prisma.voiceCall.count({
        where: { ...complaintScope, created_at: { gte: thirtyDaysAgo } },
      }),
      this.prisma.voiceCall.count({
        where: { ...complaintScope, complaints: { some: orgUnitId ? { org_unit_id: orgUnitId } : {} } },
      }),
      this.prisma.voiceCall.count({
        where: { ...complaintScope, processing_status: { in: ['failed', 'manual_review'] } },
      }),
      this.prisma.voiceCall.count({
        where: { ...complaintScope, transcript: { not: null } },
      }),
      this.prisma.voiceCall.aggregate({
        where: { ...complaintScope, confidence_score: { not: null } },
        _avg: { confidence_score: true },
      }),
    ]);

    const containmentPct =
      totalCalls > 0 ? Math.round(((totalCalls - failedProcessing) / totalCalls) * 100) : 0;

    return {
      total_calls: totalCalls,
      calls_last_30_days: callsLast30Days,
      complaints_raised: complaintsRaised,
      containment_pct: containmentPct,
      failed_processing: failedProcessing,
      transcribed,
      avg_confidence: confidenceAgg._avg.confidence_score ?? null,
    };
  }

  @Get('voice-calls')
  async listVoiceCalls(
    @Req() req: any,
    @Query('search') search?: string,
    @Query('status') status?: string,
    @Query('take') take?: string,
  ) {
    const orgUnitId = await this.resolveScopedOrgUnitId(req.user);
    const limit = Math.min(Math.max(Number(take) || 50, 1), 200);

    const calls = await this.prisma.voiceCall.findMany({
      where: {
        ...(orgUnitId ? { complaints: { some: { org_unit_id: orgUnitId } } } : {}),
        ...(status ? { processing_status: status } : {}),
        ...(search?.trim()
          ? {
              OR: [
                { call_sid: { contains: search.trim(), mode: 'insensitive' } },
                { transcript: { contains: search.trim(), mode: 'insensitive' } },
                { transcript_english: { contains: search.trim(), mode: 'insensitive' } },
              ],
            }
          : {}),
      },
      orderBy: { created_at: 'desc' },
      take: limit,
      select: {
        id: true,
        call_sid: true,
        audio_url: true,
        transcript: true,
        transcript_english: true,
        processing_status: true,
        confidence_score: true,
        attempt_number: true,
        created_at: true,
        complaints: {
          select: {
            id: true,
            status: true,
            complaint_type: true,
            description: true,
            urgency_level: true,
            org_unit: { select: { id: true, name: true, tenant_id: true } },
            ward: { select: { ward_number: true, name_en: true } },
          },
          take: 3,
        },
      },
    });

    const sids = calls.map((c) => c.call_sid).filter((s): s is string => Boolean(s));
    const exotelInteractions = sids.length
      ? await this.prisma.exotelInteraction.findMany({
          where: { call_sid: { in: sids } },
          select: {
            call_sid: true,
            customer_number: true,
            started_at: true,
            audio_url: true,
            transcript_text: true,
          },
        })
      : [];

    const exotelBySid = new Map<string, (typeof exotelInteractions)[number]>();
    for (const e of exotelInteractions) {
      if (e.call_sid) exotelBySid.set(e.call_sid, e);
    }

    return calls.map((c) => {
      const exotelMeta = c.call_sid ? exotelBySid.get(c.call_sid) : undefined;
      const complaint = c.complaints[0] ?? null;

      return {
        id: c.id,
        call_sid: c.call_sid,
        caller_number: exotelMeta?.customer_number ?? null,
        call_to: null,
        started_at: (exotelMeta?.started_at ?? c.created_at).toISOString(),
        audio_url: c.audio_url || exotelMeta?.audio_url || null,
        transcript: c.transcript || exotelMeta?.transcript_text || null,
        transcript_english: c.transcript_english ?? null,
        status: c.processing_status ?? 'unknown',
        confidence: c.confidence_score ?? null,
        attempt: c.attempt_number ?? 1,
        complaint_id: complaint?.id ?? null,
        complaint_status: complaint?.status ?? null,
        complaint_category: complaint?.complaint_type ?? null,
        complaint_description: complaint?.description ?? null,
        urgency: complaint?.urgency_level ?? null,
        org_unit_id: complaint?.org_unit?.id ?? null,
        org_unit_name: complaint?.org_unit?.name ?? null,
        ward_number: complaint?.ward?.ward_number ?? null,
        ward_name: complaint?.ward?.name_en ?? null,
        tenant_id: complaint?.org_unit?.tenant_id ?? null,
      };
    });
  }

  @Get('voice-calls/:id')
  async getVoiceCallDetail(@Param('id', ParseIntPipe) id: number) {
    const call = await this.prisma.voiceCall.findUnique({
      where: { id },
      include: {
        complaints: {
          include: {
            org_unit: { select: { id: true, name: true, branch_code: true } },
            ward: { select: { ward_number: true, name_en: true } },
          },
        },
      },
    });
    if (!call) throw new NotFoundException(`Voice call #${id} not found`);
    return call;
  }

  @Get('calls')
  async listVoiceAgentCalls(@Req() req: any, @Query('search') search?: string) {
    const orgUnitId = await this.resolveScopedOrgUnitId(req.user);

    const rows = await this.prisma.exotelInteraction.findMany({
      where: {
        ...(orgUnitId
          ? { metadata: { path: ['_webhook_meta', 'org_unit_id'], equals: orgUnitId } }
          : {}),
        ...(search?.trim()
          ? {
              OR: [
                { call_sid: { contains: search.trim(), mode: 'insensitive' } },
                { customer_number: { contains: search.trim(), mode: 'insensitive' } },
                { transcript_text: { contains: search.trim(), mode: 'insensitive' } },
              ],
            }
          : {}),
      },
      orderBy: { started_at: 'desc' },
      take: 100,
    });

    const sids = rows.map((r) => r.call_sid).filter((s): s is string => Boolean(s));
    const voiceCalls = sids.length
      ? await this.prisma.voiceCall.findMany({
          where: { call_sid: { in: sids } },
          select: {
            call_sid: true,
            processing_status: true,
            complaints: { select: { id: true }, take: 1 },
          },
        })
      : [];

    const vcBySid = new Map<string, (typeof voiceCalls)[number]>();
    for (const v of voiceCalls) {
      if (v.call_sid) vcBySid.set(v.call_sid, v);
    }

    return rows.map((r) => {
      const vc = r.call_sid ? vcBySid.get(r.call_sid) : undefined;
      const complaintId = vc?.complaints[0]?.id ?? null;
      const meta = (r.metadata as Record<string, any>) || {};
      const wm = (meta._webhook_meta as Record<string, any>) || {};

      return {
        call_sid: r.call_sid ?? r.interaction_id,
        caller_number: r.customer_number,
        call_to: wm.landing_number ?? null,
        started_at: r.started_at?.toISOString() ?? r.synced_at.toISOString(),
        duration_seconds: r.duration_seconds,
        service_selected: Boolean(wm.intent || meta.service_type),
        selections: wm.intent ? [String(wm.intent)] : [],
        poll_entered: false,
        final_status: r.status,
        complaint_created: complaintId != null,
        complaint_id: complaintId,
        phase1_status: r.status,
        phase2_status: vc?.processing_status ?? null,
        last_error: r.status === 'failed' ? 'Voicebot session failed' : null,
      };
    });
  }
}
