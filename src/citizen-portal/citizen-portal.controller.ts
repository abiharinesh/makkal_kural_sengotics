import {
  Controller,
  Get,
  Post,
  Put,
  Body,
  Req,
  Query,
  UseGuards,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import {
  CitizenPortalService,
  CreateCitizenProfileDto,
  CreateAnnouncementDto,
  CreateFeedbackDto,
} from './citizen-portal.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';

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

const ADMIN_PORTAL_ROLES = [
  'super_admin',
  'tenant_admin',
  'district_panchayat_officer',
  'municipal_commissioner',
  'block_development_officer',
  'executive_officer',
  'panchayat_admin',
  'panchayat_secretary',
  'i3c_staff',
];

@UseGuards(JwtAuthGuard)
@Controller('api/citizen')
export class CitizenPortalController {
  constructor(private readonly service: CitizenPortalService) {}

  // ── Profile Endpoints ───────────────────────────────────────────────────

  @Post('profile')
  createProfile(@Req() req: AuthenticatedRequest, @Body() dto: CreateCitizenProfileDto) {
    return this.service.createProfile(req.user.tenant_id, req.user.id, dto);
  }

  @Get('profile')
  getProfile(@Req() req: AuthenticatedRequest) {
    return this.service.getProfile(req.user.tenant_id, req.user.id);
  }

  @Put('profile')
  updateProfile(@Req() req: AuthenticatedRequest, @Body() dto: Partial<CreateCitizenProfileDto>) {
    return this.service.updateProfile(req.user.tenant_id, req.user.id, dto);
  }

  // ── Announcement Endpoints ──────────────────────────────────────────────

  @UseGuards(RolesGuard)
  @Roles(...ADMIN_PORTAL_ROLES)
  @Post('announcements')
  createAnnouncement(@Req() req: AuthenticatedRequest, @Body() dto: CreateAnnouncementDto) {
    const orgUnitId = dto.orgUnitId ?? req.user.org_unit_id;
    if (!orgUnitId && !['super_admin', 'tenant_admin'].includes(req.user.role)) {
      throw new BadRequestException('Branch ID is required');
    }
    return this.service.createAnnouncement(
      req.user.tenant_id,
      { ...dto, orgUnitId: orgUnitId ?? undefined },
      req.user.id,
    );
  }

  @Get('announcements')
  listAnnouncements(@Req() req: AuthenticatedRequest, @Query('orgUnitId') orgUnitId?: string) {
    const bId = orgUnitId ? parseInt(orgUnitId, 10) : req.user.org_unit_id;
    if (!bId && !['super_admin', 'tenant_admin'].includes(req.user.role)) {
      throw new BadRequestException('Branch ID is required');
    }
    return this.service.getAnnouncements(req.user.tenant_id, bId ?? undefined);
  }

  // ── Feedback Endpoints ──────────────────────────────────────────────────

  @Post('feedback')
  createFeedback(@Req() req: AuthenticatedRequest, @Body() dto: CreateFeedbackDto) {
    const orgUnitId = dto.orgUnitId ?? req.user.org_unit_id;
    if (!orgUnitId) {
      throw new BadRequestException('Branch ID is required');
    }
    return this.service.createFeedback(req.user.tenant_id, req.user.id, {
      ...dto,
      orgUnitId,
    });
  }

  @UseGuards(RolesGuard)
  @Roles(...ADMIN_PORTAL_ROLES)
  @Get('feedback')
  listFeedback(@Req() req: AuthenticatedRequest, @Query('orgUnitId') orgUnitId?: string) {
    const bId = orgUnitId ? parseInt(orgUnitId, 10) : req.user.org_unit_id;
    if (!bId && !['super_admin', 'tenant_admin'].includes(req.user.role)) {
      throw new BadRequestException('Branch ID is required');
    }
    return this.service.getFeedbackList(req.user.tenant_id, bId ?? undefined);
  }
}
