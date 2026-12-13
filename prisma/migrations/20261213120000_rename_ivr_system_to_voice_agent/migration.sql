-- Rename ivr_system feature flag column to voice_agent and update app_screens routes/modules
ALTER TABLE "tenant_feature_configs" RENAME COLUMN "ivr_system" TO "voice_agent";
ALTER TABLE "branch_feature_configs" RENAME COLUMN "ivr_system" TO "voice_agent";

UPDATE "app_screens"
SET
  "key" = CASE WHEN "key" = 'ivr' THEN 'voice_agent' ELSE "key" END,
  "route" = CASE WHEN "route" = '/voice-ivr' THEN '/voice-agent' ELSE "route" END,
  "module" = CASE WHEN "module" = 'ivr_system' THEN 'voice_agent' ELSE "module" END
WHERE "key" = 'ivr' OR "route" = '/voice-ivr' OR "module" = 'ivr_system';
