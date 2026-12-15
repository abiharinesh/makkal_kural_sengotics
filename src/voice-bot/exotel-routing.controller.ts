import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  ForbiddenException,
  Get,
  NotFoundException,
  Param,
  ParseIntPipe,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import type { Request } from 'express';
import { randomBytes } from 'crypto';
import { Authorize } from '../auth/decorators/authorize.decorator';
import { AuthorizationGuard } from '../auth/guards/authorization.guard';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.service';
import { ExotelSyncService } from './exotel-sync.service';
import { VoiceBotService } from './voice-bot.service';

interface AuthReq extends Request {
  user: {
    id: number;
    email: string;
    role: string;
    tenant_id: string;
    org_unit_id: number | null;
    user_type?: string;
    access_scope?: string;
  };
}

function resolveOrigin(req: Request): string {
  const xfProto = req.headers['x-forwarded-proto']?.toString().split(',')[0]?.trim();
  const xfHost = req.headers['x-forwarded-host']?.toString().split(',')[0]?.trim();
  const host = xfHost ?? req.get('host') ?? 'ivr-system-sengotics.vercel.app';
  const proto = xfProto ?? (req.protocol || 'https');
  return `${proto}://${host}`;
}

/**
 * District Collector, Corporation Commissioner, and Tenant Admin controller
 * for pulling live Exotel Voicebots/ExoPhones/Applets and assigning them
 * cleanly to municipal local bodies (`/api/exotel-routing/*`).
 */
@UseGuards(JwtAuthGuard, AuthorizationGuard)
@Authorize({ module: 'core', permissions: ['exotel.read'] })
@Controller('api/exotel-routing')
export class ExotelRoutingController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly exotelSync: ExotelSyncService,
    private readonly voiceBot: VoiceBotService,
  ) {}

  private isSuperAdmin(req: AuthReq): boolean {
    return (
      req.user.role?.toLowerCase() === 'super_admin' ||
      req.user.user_type?.toUpperCase() === 'PLATFORM_ADMIN'
    );
  }

  private isTenantWideAdmin(req: AuthReq): boolean {
    if (this.isSuperAdmin(req)) return true;
    const role = req.user.role?.toLowerCase() || '';
    return (
      req.user.access_scope === 'all_org_units' ||
      role === 'tenant_admin' ||
      role === 'district_collector' ||
      role === 'district_panchayat_officer' ||
      req.user.org_unit_id == null
    );
  }

  private async assertOrgUnitAccess(req: AuthReq, orgUnitId: number) {
    const unit = await this.prisma.orgUnit.findFirst({
      where: {
        id: orgUnitId,
        is_active: true,
        is_deleted: false,
        ...(this.isSuperAdmin(req) ? {} : { tenant_id: req.user.tenant_id }),
      },
    });
    if (!unit) {
      throw new NotFoundException(`Organization unit #${orgUnitId} not found in your jurisdiction`);
    }
    if (!this.isTenantWideAdmin(req) && req.user.org_unit_id !== orgUnitId) {
      throw new ForbiddenException('You can only configure Exotel routing for your own municipal branch');
    }
    return unit;
  }

  private buildToolUrls(origin: string, botKey: string, flowId?: string | null, toolSecret?: string | null) {
    const base = `${origin}/api/bot/by-bot/${encodeURIComponent(botKey)}`;
    return {
      bot_key: botKey,
      lookup_infra_url: `${base}/lookup-infra`,
      fetch_complaints_url: `${base}/fetch-complaints`,
      create_complaint_url: `${base}/create-complaint`,
      webhook_url: `${base}/webhook?call_sid=<call_sid>&session_id=<session_id>`,
      session_end_url: `${base}/session-end?call_sid=<call_sid>`,
      ...(flowId
        ? {
            flow_scoped_lookup_url: `${origin}/api/bot/by-bot/${encodeURIComponent(flowId)}/lookup-infra`,
          }
        : {}),
      ...(toolSecret
        ? {
            bearer_header: `Authorization: Bearer ${toolSecret}`,
          }
        : {}),
    };
  }

  @Get('catalog')
  async getCatalog(@Req() req: AuthReq) {
    const superAdmin = this.isSuperAdmin(req);
    const tenantWide = this.isTenantWideAdmin(req);
    const origin = resolveOrigin(req);

    const orgWhere: any = {
      is_active: true,
      is_deleted: false,
      ...(!superAdmin ? { tenant_id: req.user.tenant_id } : {}),
      ...(!tenantWide && req.user.org_unit_id ? { id: req.user.org_unit_id } : {}),
    };

    const assignmentWhere: any = {
      is_active: true,
      ...(!superAdmin ? { org_unit: { tenant_id: req.user.tenant_id } } : {}),
      ...(!tenantWide && req.user.org_unit_id ? { org_unit_id: req.user.org_unit_id } : {}),
    };

    const [orgUnits, bots, applets, phones, assignments] = await Promise.all([
      this.prisma.orgUnit.findMany({
        where: orgWhere,
        select: {
          id: true,
          name: true,
          branch_code: true,
          branch_type: true,
          tenant_id: true,
          voice_agent_number: true,
        },
        orderBy: { name: 'asc' },
      }),
      this.prisma.exotelBot.findMany({
        where: { is_active: true },
        orderBy: { updated_at: 'desc' },
      }),
      this.prisma.exotelApplet.findMany({
        where: {
          is_active: true,
          ...(!superAdmin
            ? { OR: [{ tenant_id: req.user.tenant_id }, { tenant_id: null }] }
            : {}),
        },
        include: {
          bot: { select: { id: true, bot_id: true, bot_name: true } },
        },
        orderBy: { updated_at: 'desc' },
      }),
      this.prisma.exotelPhoneNumber.findMany({
        where: {
          is_active: true,
          ...(!superAdmin
            ? {
                OR: [
                  { tenant_id: req.user.tenant_id },
                  { tenant_id: null },
                  { assigned_org: { tenant_id: req.user.tenant_id } },
                ],
              }
            : {}),
        },
        include: {
          assigned_org: { select: { id: true, name: true, branch_code: true } },
        },
        orderBy: { id: 'asc' },
      }),
      this.prisma.exotelBotAssignment.findMany({
        where: assignmentWhere,
        include: {
          bot: true,
          applet: true,
          phone_number: true,
          org_unit: {
            select: {
              id: true,
              name: true,
              branch_code: true,
              branch_type: true,
              tenant_id: true,
            },
          },
        },
        orderBy: { created_at: 'desc' },
      }),
    ]);

    return {
      origin,
      scope: tenantWide ? 'district_or_tenant' : 'branch_only',
      org_units: orgUnits,
      bots,
      applets,
      phone_numbers: phones,
      assignments: assignments.map((a) => ({
        ...a,
        tool_urls: this.buildToolUrls(
          origin,
          a.bot.bot_id,
          a.flow_id ?? a.applet?.flow_id ?? a.phone_number?.flow_id,
          a.tool_secret,
        ),
      })),
    };
  }

  @Post('sync')
  @Authorize({ module: 'core', permissions: ['exotel.write'] })
  async syncFromExotel(@Req() req: AuthReq) {
    const result = await this.exotelSync.syncAll(
      this.isSuperAdmin(req) ? undefined : req.user.tenant_id,
    );
    const catalog = await this.getCatalog(req);
    return { sync: result, ...catalog };
  }

  @Post('applets')
  @Authorize({ module: 'core', permissions: ['exotel.write'] })
  async registerApplet(
    @Req() req: AuthReq,
    @Body()
    body: {
      flow_id: string;
      applet_name: string;
      applet_type?: string;
      voice_url?: string;
      bot_id?: number;
      description?: string;
    },
  ) {
    const flowId = body.flow_id?.trim();
    const appletName = body.applet_name?.trim();
    if (!flowId || !appletName) {
      throw new BadRequestException('flow_id and applet_name are required');
    }
    const voiceUrl =
      body.voice_url?.trim() ||
      `https://my.exotel.com/exoml/start_voice/${flowId}`;

    return this.prisma.exotelApplet.upsert({
      where: { flow_id: flowId },
      create: {
        flow_id: flowId,
        applet_name: appletName,
        applet_type: body.applet_type?.trim() || 'voicebot',
        voice_url: voiceUrl,
        bot_id: body.bot_id ?? null,
        tenant_id: req.user.tenant_id,
        description: body.description?.trim() || null,
        is_active: true,
      },
      update: {
        applet_name: appletName,
        applet_type: body.applet_type?.trim() || 'voicebot',
        voice_url: voiceUrl,
        ...(body.bot_id !== undefined ? { bot_id: body.bot_id } : {}),
        ...(body.description !== undefined
          ? { description: body.description?.trim() || null }
          : {}),
        tenant_id: req.user.tenant_id,
        is_active: true,
        updated_at: new Date(),
      },
    });
  }

  @Post('bots')
  @Authorize({ module: 'core', permissions: ['exotel.write'] })
  async registerBot(
    @Body()
    body: {
      bot_id: string;
      bot_name: string;
      bot_version?: string;
      flow_id?: string;
      description?: string;
    },
  ) {
    const botId = body.bot_id?.trim();
    const botName = body.bot_name?.trim();
    if (!botId || !botName) {
      throw new BadRequestException('bot_id and bot_name are required');
    }
    return this.prisma.exotelBot.upsert({
      where: { bot_id: botId },
      create: {
        bot_id: botId,
        bot_name: botName,
        bot_version: body.bot_version?.trim() || 'v1',
        flow_id: body.flow_id?.trim() || null,
        description: body.description?.trim() || null,
        is_active: true,
      },
      update: {
        bot_name: botName,
        ...(body.bot_version ? { bot_version: body.bot_version.trim() } : {}),
        ...(body.flow_id !== undefined ? { flow_id: body.flow_id?.trim() || null } : {}),
        ...(body.description !== undefined
          ? { description: body.description?.trim() || null }
          : {}),
        is_active: true,
        updated_at: new Date(),
      },
    });
  }

  @Post('assignments')
  @Authorize({ module: 'core', permissions: ['exotel.write'] })
  async assignBotToOrg(
    @Req() req: AuthReq,
    @Body()
    body: {
      bot_id: number;
      org_unit_id: number;
      applet_id?: number;
      flow_id?: string;
      phone_number_id?: number;
    },
  ) {
    const unit = await this.assertOrgUnitAccess(req, Number(body.org_unit_id));
    const bot = await this.prisma.exotelBot.findUnique({
      where: { id: Number(body.bot_id) },
    });
    if (!bot) throw new NotFoundException(`Exotel bot #${body.bot_id} not found`);

    let phone: any = null;
    if (body.phone_number_id) {
      phone = await this.prisma.exotelPhoneNumber.findUnique({
        where: { id: Number(body.phone_number_id) },
      });
      if (!phone) {
        throw new NotFoundException(`Exotel phone #${body.phone_number_id} not found`);
      }
      await this.prisma.exotelPhoneNumber.update({
        where: { id: phone.id },
        data: {
          assigned_org_id: unit.id,
          assigned_at: new Date(),
          assigned_by: req.user.id,
          tenant_id: unit.tenant_id,
        },
      });
      await this.prisma.orgUnit.update({
        where: { id: unit.id },
        data: { voice_agent_number: phone.phone_number },
      });
    }

    let applet: any = null;
    if (body.applet_id) {
      applet = await this.prisma.exotelApplet.findUnique({
        where: { id: Number(body.applet_id) },
      });
      if (applet) {
        await this.prisma.exotelApplet.update({
          where: { id: applet.id },
          data: { bot_id: bot.id, tenant_id: unit.tenant_id },
        });
      }
    }

    const resolvedFlowId =
      body.flow_id?.trim() || applet?.flow_id || phone?.flow_id || bot.flow_id || null;

    const existing = await this.prisma.exotelBotAssignment.findFirst({
      where: {
        bot_id: bot.id,
        org_unit_id: unit.id,
        is_active: true,
      },
    });

    const toolSecret =
      existing?.tool_secret || `exo_tool_${randomBytes(12).toString('hex')}`;

    const assignment = existing
      ? await this.prisma.exotelBotAssignment.update({
          where: { id: existing.id },
          data: {
            tenant_id: unit.tenant_id,
            applet_id: applet?.id ?? existing.applet_id,
            flow_id: resolvedFlowId,
            phone_number_id: phone?.id ?? existing.phone_number_id,
            tool_secret: toolSecret,
            assigned_by: req.user.id,
          },
          include: { bot: true, applet: true, phone_number: true, org_unit: true },
        })
      : await this.prisma.exotelBotAssignment.create({
          data: {
            tenant_id: unit.tenant_id,
            bot_id: bot.id,
            applet_id: applet?.id ?? null,
            flow_id: resolvedFlowId,
            phone_number_id: phone?.id ?? null,
            org_unit_id: unit.id,
            tool_secret: toolSecret,
            allowed_tools: {
              lookup_infra: true,
              fetch_complaints: true,
              create_complaint: true,
            },
            assigned_by: req.user.id,
            is_active: true,
          },
          include: { bot: true, applet: true, phone_number: true, org_unit: true },
        });

    const origin = resolveOrigin(req);
    return {
      ...assignment,
      tool_urls: this.buildToolUrls(origin, bot.bot_id, resolvedFlowId, toolSecret),
    };
  }

  @Delete('assignments/:id')
  @Authorize({ module: 'core', permissions: ['exotel.write'] })
  async removeAssignment(@Req() req: AuthReq, @Param('id', ParseIntPipe) id: number) {
    const existing = await this.prisma.exotelBotAssignment.findUnique({
      where: { id },
      include: { org_unit: true },
    });
    if (!existing) throw new NotFoundException(`Assignment #${id} not found`);
    await this.assertOrgUnitAccess(req, existing.org_unit_id);

    return this.prisma.exotelBotAssignment.update({
      where: { id },
      data: { is_active: false },
    });
  }

  @Post('test-tool')
  async testToolRouting(
    @Body()
    body: {
      tool: 'lookup-infra' | 'fetch-complaints';
      bot_key: string;
      area_name?: string;
      ward_number?: string;
      pole_id?: string;
      caller_phone?: string;
      complaint_id?: string;
    },
  ) {
    if (!body.bot_key?.trim()) {
      throw new BadRequestException('bot_key (Bot ID, Flow ID, or Tool Secret) is required');
    }
    const routing = await this.voiceBot.resolveBotRoutingContext({
      bot_key: body.bot_key.trim(),
    });
    const response =
      body.tool === 'fetch-complaints'
        ? await this.voiceBot.fetchBotComplaints({
            bot_key: body.bot_key.trim(),
            caller_phone: body.caller_phone,
            complaint_id: body.complaint_id,
          })
        : await this.voiceBot.lookupInfra({
            bot_key: body.bot_key.trim(),
            area_name: body.area_name,
            ward_number: body.ward_number,
            pole_id: body.pole_id,
          });

    return {
      resolved_org_unit: routing.orgUnit
        ? {
            id: routing.orgUnit.id,
            name: routing.orgUnit.name,
            branch_code: routing.orgUnit.branch_code,
          }
        : null,
      resolved_by: routing.resolvedBy,
      tool_response: response,
    };
  }
}
