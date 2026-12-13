import { Body, Controller, Get, Logger, Post, Query, Req, Res, UseGuards } from '@nestjs/common';
import type { Response } from 'express';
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

/**
 * Exotel AI Voice Bot webhook & tool controller (`/api/bot/*`).
 */
@Controller('api/bot')
export class VoiceBotController {
  private readonly logger = new Logger(VoiceBotController.name);

  constructor(private readonly voiceBotService: VoiceBotService) {}

  // ── Bot Tool: Create Complaint ────────────────────────────────────────────

  @Post('create-complaint')
  async handleCreateComplaintPost(
    @Body()
    body: {
      service_type?: string;
      ward_number?: number | string;
      pole_id?: string;
      issue_description?: string;
      caller_phone?: string;
      call_to?: string;
      voice_agent_number?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] POST /api/bot/create-complaint: ${JSON.stringify(body)}`);
      const result = await this.voiceBotService.createBotComplaint(body);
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

  @Get('create-complaint')
  async handleCreateComplaintGet(
    @Query()
    query: {
      service_type?: string;
      ward_number?: number | string;
      pole_id?: string;
      issue_description?: string;
      caller_phone?: string;
      call_to?: string;
      voice_agent_number?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] GET /api/bot/create-complaint: ${JSON.stringify(query)}`);
      const result = await this.voiceBotService.createBotComplaint(query);
      return res.status(200).json(result);
    } catch (err) {
      this.logger.error(`[BOT-TOOL] Error in GET create-complaint: ${(err as Error).message}`);
      return res.status(500).json({
        success: false,
        complaint_id: null,
        message: 'Failed to register complaint. Please try again or contact the local office.',
      });
    }
  }

  // ── Bot Tool: Fetch Complaints ────────────────────────────────────────────

  @Get('fetch-complaints')
  async handleFetchComplaintsGet(
    @Query()
    query: {
      caller_phone?: string;
      complaint_id?: string;
      service_type?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] GET /api/bot/fetch-complaints: ${JSON.stringify(query)}`);
      const result = await this.voiceBotService.fetchBotComplaints(query);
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

  @Post('fetch-complaints')
  async handleFetchComplaintsPost(
    @Body()
    body: {
      caller_phone?: string;
      complaint_id?: string;
      service_type?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] POST /api/bot/fetch-complaints: ${JSON.stringify(body)}`);
      const result = await this.voiceBotService.fetchBotComplaints(body);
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

  // ── Bot Tool: Lookup Infrastructure ───────────────────────────────────────

  @Get('lookup-infra')
  async handleLookupInfraGet(
    @Query()
    query: {
      pole_id?: string;
      ward_number?: number | string;
      area_name?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] GET /api/bot/lookup-infra: ${JSON.stringify(query)}`);
      const result = await this.voiceBotService.lookupInfra(query);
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

  @Post('lookup-infra')
  async handleLookupInfraPost(
    @Body()
    body: {
      pole_id?: string;
      ward_number?: number | string;
      area_name?: string;
      branch_code?: string;
      org_unit_id?: number | string;
    },
    @Res() res: Response,
  ) {
    try {
      this.logger.log(`[BOT-TOOL] POST /api/bot/lookup-infra: ${JSON.stringify(body)}`);
      const result = await this.voiceBotService.lookupInfra(body);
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

  // ── Bot Webhooks: Session Start / Transcript Events / Pre-Agent Transfer / Session End ──

  @Post('session-end')
  async handleSessionEndPost(@Body() body: any, @Res() res: Response) {
    try {
      this.logger.log(`[BOT-WEBHOOK] Session end received: ${JSON.stringify(body).slice(0, 200)}...`);
      await this.voiceBotService.handleBotSessionEnd(body);
      return res.status(200).json(
        exotelWebhookResponse('session_end', {}, { message: 'Session end processed successfully' }),
      );
    } catch (err) {
      this.logger.error(`[BOT-WEBHOOK] Session end error: ${(err as Error).message}`);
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
  async handleWebhookPost(@Body() body: any, @Res() res: Response) {
    try {
      this.logger.log(`[BOT-WEBHOOK] Webhook received: ${JSON.stringify(body).slice(0, 200)}...`);
      const result = await this.voiceBotService.handleBotWebhook(body);
      const method = String(body?.session_state || body?.method || 'session_start');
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
