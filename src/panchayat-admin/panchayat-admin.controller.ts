import {
  Controller,
  Get,
  Post,
  Put,
  Delete,
  Patch,
  Body,
  Param,
  Query,
  ParseIntPipe,
  UseGuards,
  Req,
  Res,
  ForbiddenException,
  BadRequestException,
} from '@nestjs/common';
import type { Response } from 'express';
import { PanchayatAdminService } from './panchayat-admin.service';
import { ElectricianOpsService } from '../field-ops/field-ops.service';
import { PlumberOpsService } from '../plumber/plumber-ops.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AuthorizationGuard } from '../auth/guards/authorization.guard';
import { Authorize } from '../auth/decorators/authorize.decorator';

interface AuthenticatedRequest {
  user: {
    id: number;
    email: string;
    role: string;
    org_unit_id: number | null;
    tenant_id: string;
    user_type: string;
    employee_id: number | null;
    access_scope: string;
  };
}

@UseGuards(JwtAuthGuard, AuthorizationGuard)
@Authorize({ module: 'core' })
@Controller('api/admin')
export class PanchayatAdminController {
  constructor(
    private readonly service: PanchayatAdminService,
    private readonly electricianOps: ElectricianOpsService,
    private readonly plumberOps: PlumberOpsService,
  ) {}

  /**
   * Extract the caller's org unit id from the JWT user.
   * Throws rather than silently defaulting — a null primary_org_unit_id means
   * the account is misconfigured (or is a super admin with no org-unit
   * context), and defaulting to org unit #1 would silently leak/mutate the
   * wrong tenant's data.
   */
  private getPanchayatId(req: AuthenticatedRequest): number {
    if (!req.user.org_unit_id) {
      throw new ForbiddenException(
        'Your account has no assigned panchayat/branch. Contact your administrator.',
      );
    }
    return req.user.org_unit_id;
  }

  // ── Profile ────────────────────────────────────────────────────────────
  @Get('me')
  getMe(@Req() req: AuthenticatedRequest) {
    return this.service.getMe(req.user.id);
  }

  @Get('branding')
  getBranding(@Req() req: AuthenticatedRequest) {
    const pid = this.getPanchayatId(req);
    return this.service.getBranding(pid);
  }

  @Put('profile')
  updateProfile(
    @Req() req: AuthenticatedRequest,
    @Body()
    body: {
      officer_name?: string;
      email?: string;
      phone?: string;
      org_unit_name?: string;
      photo_url?: string;
      // Branding & panchayat config fields
      logo_url?: string;
      secondary_logo_url?: string;
      favicon_url?: string;
      software_name_ta?: string;
      software_name_en?: string;
      software_tagline_ta?: string;
      software_tagline_en?: string;
      primary_color?: string;
      secondary_color?: string;
      welcome_audio_url?: string;
      contact_phone?: string;
      contact_email?: string;
      address?: string;
      voice_agent_number?: string;
      district?: string;
      taluk?: string;
      branch_code?: string;
    },
  ) {
    return this.service.updateProfile(req.user.id, body);
  }

  // ── Stats ──────────────────────────────────────────────────────────────
  @Authorize({ module: 'core', permissions: ['dashboard.read'] })
  @Get('dashboard/insights')
  async getDashboardInsights(@Req() req: AuthenticatedRequest) {
    return this.service.getDashboardInsights(
      req.user.org_unit_id,
      req.user.tenant_id,
      req.user.access_scope,
    );
  }

  @Authorize({ module: 'core', permissions: ['dashboard.read'] })
  @Get('stats')
  async getStats(@Req() req: AuthenticatedRequest) {
    return this.service.getStats(
      req.user.org_unit_id,
      req.user.tenant_id,
      req.user.access_scope,
    );
  }

  // ── Pole Management ─────────────────────────────────────────────────────
  @Authorize({ module: 'street_light_mgmt', permissions: ['street_lights.write'] })
  @Post('poles')
  async createPole(
    @Req() req: AuthenticatedRequest,
    @Body()
    body: {
      pole_number?: string;
      keypad_id?: string;
      latitude?: number;
      longitude?: number;
      landmarks?: string[];
    },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.createPole(pid, body);
  }

  @Authorize({ module: 'street_light_mgmt', permissions: ['street_lights.read'] })
  @Get('poles')
  async listPoles(@Req() req: AuthenticatedRequest) {
    return this.service.listPoles(
      req.user.org_unit_id,
      req.user.tenant_id,
      req.user.access_scope,
    );
  }

  @Authorize({ module: 'street_light_mgmt', permissions: ['street_lights.write'] })
  @Put('poles/:id')
  async updatePole(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Body()
    body: {
      pole_number?: string;
      keypad_id?: string;
      latitude?: number;
      longitude?: number;
      landmarks?: string[];
    },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.updatePole(pid, id, body);
  }

  @Authorize({ module: 'street_light_mgmt', permissions: ['street_lights.delete'] })
  @Delete('poles/:id')
  async deletePole(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.deletePole(pid, id);
  }

  // ── Complaint Management ────────────────────────────────────────────────
  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.read'] })
  @Get('complaints')
  async listComplaints(
    @Req() req: AuthenticatedRequest,
    @Query('status') status?: string,
  ) {
    return this.service.listComplaints(
      req.user.org_unit_id,
      req.user.tenant_id,
      req.user.access_scope,
      status,
    );
  }

  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.write'] })
  @Post('complaints')
  async createComplaint(
    @Req() req: AuthenticatedRequest,
    @Body()
    body: {
      pole_id: number;
      complaint_type?: string;
      description?: string;
      urgency_level?: string;
      caller_language?: string;
      caller_emotion?: string;
    },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.createComplaint(pid, body);
  }

  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.write', 'complaints.resolve'] })
  @Patch('complaints/:id/status')
  async updateComplaintStatus(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { status: string },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.updateComplaintStatus(
      pid,
      id,
      body.status,
    );
  }

  /** Assign a pole to a manual_review complaint + auto-learn the caller's landmark. */
  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.resolve', 'complaints.write'] })
  @Patch('complaints/:id/resolve')
  async resolveComplaint(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { pole_id: number },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.resolveComplaint(
      pid,
      id,
      body.pole_id,
    );
  }

  /** Assign complaint to an electrician (same panchayat). */
  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.assign'] })
  @Patch('complaints/:id/assign-electrician')
  async assignElectrician(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { electrician_user_id: number },
  ) {
    const pid = this.getPanchayatId(req);
    return this.service.assignElectrician(
      pid,
      id,
      body.electrician_user_id,
    );
  }

  // ── Field electricians & exports ─────────────────────────────────────
  @Authorize({ module: 'core', permissions: ['employees.read'] })
  @Get('electricians')
  async listElectricians(@Req() req: AuthenticatedRequest) {
    const pid = this.getPanchayatId(req);
    return this.electricianOps.listElectricians(pid);
  }

  @Authorize({ module: 'core', permissions: ['employees.write', 'users.write'] })
  @Post('electricians')
  async createElectrician(
    @Req() req: AuthenticatedRequest,
    @Body() body: { email: string; password: string; phone_e164?: string },
  ) {
    const pid = this.getPanchayatId(req);
    return this.electricianOps.createElectricianForPanchayat(
      pid,
      body,
    );
  }

  @Authorize({ module: 'core', permissions: ['employees.read'] })
  @Get('electricians/:id/stats')
  async electricianStats(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Query('preset') preset: string,
    @Query('date_from') dateFrom?: string,
    @Query('date_to') dateTo?: string,
  ) {
    if (!preset) throw new BadRequestException('preset query required');
    const pid = this.getPanchayatId(req);
    return this.electricianOps.getElectricianStats(
      id,
      pid,
      preset,
      dateFrom,
      dateTo,
    );
  }

  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.export', 'reports.export'] })
  @Post('exports/electrician-resolved')
  async startElectricianExport(
    @Req() req: AuthenticatedRequest,
    @Body()
    body: {
      electrician_user_id: number;
      preset: string;
      date_from?: string;
      date_to?: string;
    },
  ) {
    const pid = this.getPanchayatId(req);
    return this.electricianOps.createResolvedExportJob({
      createdByUserId: req.user.id,
      scopedPanchayatId: pid,
      electricianId: body.electrician_user_id,
      preset: body.preset,
      dateFrom: body.date_from,
      dateTo: body.date_to,
    });
  }

  @Get('exports/:jobId')
  getExportJob(
    @Req() req: AuthenticatedRequest,
    @Param('jobId', ParseIntPipe) jobId: number,
  ) {
    return this.electricianOps.getExportJob(jobId, {
      id: req.user.id,
      role: req.user.role,
      org_unit_id: req.user.org_unit_id,
    });
  }

  @Get('exports/:jobId/download')
  async downloadExport(
    @Req() req: AuthenticatedRequest,
    @Res() res: Response,
    @Param('jobId', ParseIntPipe) jobId: number,
  ) {
    const meta = await this.electricianOps.getExportJob(jobId, {
      id: req.user.id,
      role: req.user.role,
      org_unit_id: req.user.org_unit_id,
    });
    if (meta.status !== 'ready' || !meta.download_url) {
      throw new BadRequestException('Export not ready or failed');
    }
    const abs = this.electricianOps.resolveExportAbsolutePath(
      meta.download_url,
    );
    res.download(abs, `electrician-export-job-${jobId}.zip`);
  }

  // ── Field plumbers ─────────────────────────────────────────────────────
  @Authorize({ module: 'core', permissions: ['employees.read'] })
  @Get('plumbers')
  async listPlumbers(@Req() req: AuthenticatedRequest) {
    const pid = this.getPanchayatId(req);
    return this.plumberOps.listPlumbers(pid);
  }

  @Authorize({ module: 'core', permissions: ['employees.write', 'users.write'] })
  @Post('plumbers')
  async createPlumber(
    @Req() req: AuthenticatedRequest,
    @Body() body: { email: string; password: string; phone_e164?: string },
  ) {
    const pid = this.getPanchayatId(req);
    return this.plumberOps.createPlumberForPanchayat(
      pid,
      body,
    );
  }

  @Authorize({ module: 'core', permissions: ['employees.read'] })
  @Get('plumbers/:id/stats')
  async plumberStats(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Query('preset') preset: string,
    @Query('date_from') dateFrom?: string,
    @Query('date_to') dateTo?: string,
  ) {
    if (!preset) throw new BadRequestException('preset query required');
    const pid = this.getPanchayatId(req);
    return this.plumberOps.getPlumberStats(
      id,
      pid,
      preset,
      dateFrom,
      dateTo,
    );
  }

  /** Assign complaint to a plumber (same panchayat). */
  @Authorize({ module: 'complaint_mgmt', permissions: ['complaints.assign'] })
  @Patch('complaints/:id/assign-plumber')
  async assignPlumber(
    @Req() req: AuthenticatedRequest,
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { plumber_user_id: number },
  ) {
    const pid = this.getPanchayatId(req);
    return this.plumberOps.assignPlumber(
      pid,
      id,
      body.plumber_user_id,
    );
  }
}
