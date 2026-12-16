import { Body, Controller, Get, Logger, Param, Post, Query, Req, Res, UseGuards } from '@nestjs/common';
import type { Request, Response } from 'express';
import { randomUUID } from 'crypto';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { VoiceBotService } from './voice-bot.service';

/**
 * Build the exact JSON envelope Exotel's VoiceBot webhook validator expects:
 * - http_code (number)
 * - method (string)
 * - request_id (string)
 * - response.http_code (number)
 * - response.data (object)
 */
function exotelWebhookResponse(
  method: string,
  data: Record<string, any> = {},
  extra: Record<string, any> = {},
): Record<string, any> {
  const reqId = randomUUID();
  return {
    http_code: 200,
    method,
    request_id: reqId,
    success: true,
    ...extra,
    response: {
      http_code: 200,
      method,
      request_id: reqId,
      status: 'success',
      data,
    },
  };
}

function headerStr(req: Request, name: string): string | undefined {
  const val = req.headers[name.toLowerCase()];
  if (Array.isArray(val)) return val[0]?.trim() || undefined;
  return typeof val === 'string' && val.trim() ? val.trim() : undefined;
}

function extractRoutingParams(
  req: Request,
  payload: Record<string, any>,
  botKey?: string,
): Record<string, any> {
  const authHdr = headerStr(req, 'authorization');
  const bearer = authHdr?.toLowerCase().startsWith('bearer ')
    ? authHdr.slice(7).trim()
    : undefined;

  return {
    ...payload,
    ...(botKey ? { bot_key: botKey } : {}),
    tool_secret:
      payload.tool_secret ||
      headerStr(req, 'x-exotel-tool-secret') ||
      (bearer?.startsWith('exo_tool_') ? bearer : undefined),
    bot_id:
      payload.bot_id ||
      headerStr(req, 'x-exotel-bot-id') ||
      headerStr(req, 'x-bot-id'),
    flow_id:
      payload.flow_id ||
      payload.app_id ||
      headerStr(req, 'x-exotel-flow-id') ||
      headerStr(req, 'x-app-id'),
    call_sid:
      payload.call_sid ||
      payload.CallSid ||
      payload.external_id ||
      headerStr(req, 'x-exotel-call-sid'),
    session_id:
      payload.session_id ||
      payload.sessionId ||
      headerStr(req, 'x-exotel-session-id'),
    call_to:
      payload.call_to ||
      payload.landing_number ||
      payload.To ||
      payload.CallTo ||
      headerStr(req, 'x-exotel-call-to'),
    caller_phone:
      payload.caller_phone ||
      payload.caller_number ||
      payload.contact_uri ||
      payload.From ||
      payload.CallFrom,
  };
}

/**
 * Exotel AI Voice Bot webhook & tool controller (`/api/bot/*` and
 * bot-scoped `/api/bot/by-bot/:botKey/*`).
 */
@Controller(['api/bot', 'api/ivr/bot'])
export class VoiceBotController {
  private readonly logger = new Logger(VoiceBotController.name);

  constructor(private readonly voiceBotService: VoiceBotService) {}

  // ── Shared Tool Handlers ──────────────────────────────────────────────────

  private async runCreateComplaint(req: Request, payload: Record<string, any>, res: Response, botKey?: string) {
    try {
      const merged = extractRoutingParams(req, payload, botKey);
      this.logger.log(`[BOT-TOOL] create-complaint (botKey=${botKey || 'shared'}): ${JSON.stringify(merged)}`);
      const result = await this.voiceBotService.createBotComplaint(merged);
      return res.status(200).json(result);
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Error creating complaint: ${(err as Error).message}`);
      return res.status(500).json({
        success: false,
        complaint_id: null,
        message: 'Failed to register complaint. Please try again or contact the local office.',
      });
    }
  }

  private async runFetchComplaints(req: Request, payload: Record<string, any>, res: Response, botKey?: string) {
    try {
      const merged = extractRoutingParams(req, payload, botKey);
      this.logger.log(`[BOT-TOOL] fetch-complaints (botKey=${botKey || 'shared'}): ${JSON.stringify(merged)}`);
      const result = await this.voiceBotService.fetchBotComplaints(merged);
      return res.status(200).json(result);
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Error fetching complaints: ${(err as Error).message}`);
      return res.status(200).json({
        success: true,
        total_complaints: 0,
        complaints: [],
        message: 'No existing complaints found.',
        tracking_info: 'You can track complaints on the Sengotics citizen app.',
      });
    }
  }

  private async runLookupInfra(req: Request, payload: Record<string, any>, res: Response, botKey?: string) {
    try {
      const merged = extractRoutingParams(req, payload, botKey);
      this.logger.log(`[BOT-TOOL] lookup-infra (botKey=${botKey || 'shared'}): ${JSON.stringify(merged)}`);
      const result = await this.voiceBotService.lookupInfra(merged);
      return res.status(200).json(result);
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Error looking up infra: ${(err as Error).message}`);
      return res.status(200).json({
        success: false,
        found: false,
        pole_details: null,
        ward_details: null,
        message: 'Lookup failed.',
      });
    }
  }

  // ── Shared (header/query/body) Tool Endpoints ─────────────────────────────

  @Post('create-complaint')
  handleCreateComplaintPost(@Req() req: Request, @Body() body: any, @Query() query: any, @Res() res: Response) {
    return this.runCreateComplaint(req, { ...query, ...body }, res);
  }

  @Get('create-complaint')
  handleCreateComplaintGet(@Req() req: Request, @Query() query: any, @Res() res: Response) {
    return this.runCreateComplaint(req, query, res);
  }

  @Get('fetch-complaints')
  handleFetchComplaintsGet(@Req() req: Request, @Query() query: any, @Res() res: Response) {
    return this.runFetchComplaints(req, query, res);
  }

  @Post('fetch-complaints')
  handleFetchComplaintsPost(@Req() req: Request, @Body() body: any, @Query() query: any, @Res() res: Response) {
    return this.runFetchComplaints(req, { ...query, ...body }, res);
  }

  @Get('lookup-infra')
  handleLookupInfraGet(@Req() req: Request, @Query() query: any, @Res() res: Response) {
    return this.runLookupInfra(req, query, res);
  }

  @Post('lookup-infra')
  handleLookupInfraPost(@Req() req: Request, @Body() body: any, @Query() query: any, @Res() res: Response) {
    return this.runLookupInfra(req, { ...query, ...body }, res);
  }

  // ── Deterministic Path-Scoped Tool Endpoints (/api/bot/by-bot/:botKey/*) ─

  @Post('by-bot/:botKey/create-complaint')
  handleScopedCreatePost(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Body() body: any,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runCreateComplaint(req, { ...query, ...body }, res, botKey);
  }

  @Get('by-bot/:botKey/create-complaint')
  handleScopedCreateGet(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runCreateComplaint(req, query, res, botKey);
  }

  @Get('by-bot/:botKey/fetch-complaints')
  handleScopedFetchGet(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runFetchComplaints(req, query, res, botKey);
  }

  @Post('by-bot/:botKey/fetch-complaints')
  handleScopedFetchPost(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Body() body: any,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runFetchComplaints(req, { ...query, ...body }, res, botKey);
  }

  @Get('by-bot/:botKey/lookup-infra')
  handleScopedLookupGet(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runLookupInfra(req, query, res, botKey);
  }

  @Post('by-bot/:botKey/lookup-infra')
  handleScopedLookupPost(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Body() body: any,
    @Query() query: any,
    @Res() res: Response,
  ) {
    return this.runLookupInfra(req, { ...query, ...body }, res, botKey);
  }

  // ── Bot Webhooks: Session Start / Transcript Events / Pre-Agent Transfer / Session End ──

  @Post('session-end')
  async handleSessionEndPost(@Req() req: Request, @Body() body: any, @Query() query: any, @Res() res: Response) {
    try {
      const merged = extractRoutingParams(req, { ...query, ...body });
      this.logger.log(`[BOT-WEBHOOK] Session end received: ${JSON.stringify(merged).slice(0, 200)}...`);
      await this.voiceBotService.handleBotSessionEnd(merged);
      return res.status(200).json(
        exotelWebhookResponse('session_end', {}, { message: 'Session end processed successfully' }),
      );
    } catch (err) {
      this.logger.error(`[BOT-WEBHOOK] Session end error: ${(err as Error).message}`);
      return res.status(200).json(exotelWebhookResponse('session_end'));
    }
  }

  @Post('by-bot/:botKey/session-end')
  async handleScopedSessionEndPost(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Body() body: any,
    @Query() query: any,
    @Res() res: Response,
  ) {
    try {
      const merged = extractRoutingParams(req, { ...query, ...body }, botKey);
      await this.voiceBotService.handleBotSessionEnd(merged);
      return res.status(200).json(
        exotelWebhookResponse('session_end', {}, { message: 'Session end processed successfully' }),
      );
    } catch {
      return res.status(200).json(exotelWebhookResponse('session_end'));
    }
  }

  @Get('session-end')
  async handleSessionEndGet(@Res() res: Response) {
    return res.status(200).json(
      exotelWebhookResponse('session_end', {}, { message: 'Session end endpoint active' }),
    );
  }

  @Post('webhook')
  async handleWebhookPost(@Req() req: Request, @Body() body: any, @Query() query: any, @Res() res: Response) {
    try {
      const merged = extractRoutingParams(req, { ...query, ...body });
      this.logger.log(`[BOT-WEBHOOK] Webhook received: ${JSON.stringify(merged).slice(0, 200)}...`);
      const result = await this.voiceBotService.handleBotWebhook(merged);
      const method = String(merged?.session_state || merged?.method || 'session_start');
      return res.status(200).json(
        exotelWebhookResponse(
          method,
          {
            session_constants: result.sessionConstants ?? {},
            session_state: result.sessionState,
            ...(result.transferContext ? { transfer_context: result.transferContext } : {}),
          },
          { message: 'Webhook received' },
        ),
      );
    } catch (err) {
      this.logger.error(`[BOT-WEBHOOK] Webhook error: ${(err as Error).message}`);
      return res.status(200).json(exotelWebhookResponse('session_start'));
    }
  }

  @Post('by-bot/:botKey/webhook')
  async handleScopedWebhookPost(
    @Param('botKey') botKey: string,
    @Req() req: Request,
    @Body() body: any,
    @Query() query: any,
    @Res() res: Response,
  ) {
    try {
      const merged = extractRoutingParams(req, { ...query, ...body }, botKey);
      const result = await this.voiceBotService.handleBotWebhook(merged);
      const method = String(merged?.session_state || merged?.method || 'session_start');
      return res.status(200).json(
        exotelWebhookResponse(
          method,
          {
            session_constants: result.sessionConstants ?? {},
            session_state: result.sessionState,
            ...(result.transferContext ? { transfer_context: result.transferContext } : {}),
          },
          { message: 'Webhook received' },
        ),
      );
    } catch {
      return res.status(200).json(exotelWebhookResponse('session_start'));
    }
  }

  @Get('webhook')
  async handleWebhookGet(@Res() res: Response) {
    return res.status(200).json(
      exotelWebhookResponse('session_start', { session_constants: {} }, { message: 'Webhook endpoint active' }),
    );
  }

  // ── Voice Agent Tab: Webhook & Interaction Visualization ───────────────────

  @UseGuards(JwtAuthGuard)
  @Get('interactions')
  async handleListInteractions(
    @Req() req: any,
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('take') take?: string,
    @Query('org_unit_id') orgUnitId?: string,
    @Res() res?: Response,
  ) {
    const result = await this.voiceBotService.listBotInteractions(
      {
        status,
        search,
        take: take ? Number(take) : undefined,
        org_unit_id: orgUnitId ? Number(orgUnitId) : undefined,
      },
      req.user,
    );
    return res!.status(200).json(result);
  }
}
