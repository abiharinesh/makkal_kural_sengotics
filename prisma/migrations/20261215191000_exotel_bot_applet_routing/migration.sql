-- Extend Exotel management tables for Applet/Flow IDs, SIP DIDs, and scoped Bot Tool Routing

ALTER TABLE "exotel_phone_numbers"
  ADD COLUMN IF NOT EXISTS "voice_url" TEXT,
  ADD COLUMN IF NOT EXISTS "flow_id" TEXT,
  ADD COLUMN IF NOT EXISTS "sip_did" TEXT,
  ADD COLUMN IF NOT EXISTS "tenant_id" TEXT;

CREATE INDEX IF NOT EXISTS "exotel_phone_numbers_flow_id_idx" ON "exotel_phone_numbers"("flow_id");
CREATE INDEX IF NOT EXISTS "exotel_phone_numbers_sip_did_idx" ON "exotel_phone_numbers"("sip_did");

ALTER TABLE "exotel_bots"
  ADD COLUMN IF NOT EXISTS "assistant_id" TEXT,
  ADD COLUMN IF NOT EXISTS "assistant_name" TEXT,
  ADD COLUMN IF NOT EXISTS "flow_id" TEXT,
  ADD COLUMN IF NOT EXISTS "supported_languages" TEXT[] DEFAULT ARRAY[]::TEXT[],
  ADD COLUMN IF NOT EXISTS "webhook_config" JSONB,
  ADD COLUMN IF NOT EXISTS "tools_snapshot" JSONB;

CREATE TABLE IF NOT EXISTS "exotel_applets" (
  "id" SERIAL PRIMARY KEY,
  "flow_id" TEXT NOT NULL,
  "applet_name" TEXT NOT NULL,
  "applet_type" TEXT NOT NULL DEFAULT 'voicebot',
  "voice_url" TEXT,
  "bot_id" INTEGER REFERENCES "exotel_bots"("id") ON DELETE SET NULL ON UPDATE CASCADE,
  "tenant_id" TEXT,
  "description" TEXT,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX IF NOT EXISTS "exotel_applets_flow_id_key" ON "exotel_applets"("flow_id");
CREATE INDEX IF NOT EXISTS "exotel_applets_tenant_id_idx" ON "exotel_applets"("tenant_id");

ALTER TABLE "exotel_bot_assignments"
  DROP CONSTRAINT IF EXISTS "exotel_bot_assignments_bot_id_phone_number_id_org_unit_id_key";
DROP INDEX IF EXISTS "exotel_bot_assignments_bot_id_phone_number_id_org_unit_id_key";

ALTER TABLE "exotel_bot_assignments"
  ALTER COLUMN "phone_number_id" DROP NOT NULL,
  ADD COLUMN IF NOT EXISTS "tenant_id" TEXT,
  ADD COLUMN IF NOT EXISTS "applet_id" INTEGER REFERENCES "exotel_applets"("id") ON DELETE SET NULL ON UPDATE CASCADE,
  ADD COLUMN IF NOT EXISTS "flow_id" TEXT,
  ADD COLUMN IF NOT EXISTS "tool_secret" TEXT,
  ADD COLUMN IF NOT EXISTS "allowed_tools" JSONB;

CREATE UNIQUE INDEX IF NOT EXISTS "exotel_bot_assignments_tool_secret_key" ON "exotel_bot_assignments"("tool_secret");
CREATE INDEX IF NOT EXISTS "exotel_bot_assignments_flow_id_idx" ON "exotel_bot_assignments"("flow_id");
CREATE INDEX IF NOT EXISTS "exotel_bot_assignments_tenant_id_idx" ON "exotel_bot_assignments"("tenant_id");
