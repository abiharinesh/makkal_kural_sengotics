-- Add QR, NFC, and RFID tracking columns to waste_bins and waste_bin_readings

ALTER TABLE "waste_bins"
  ADD COLUMN IF NOT EXISTS "qr_code" TEXT,
  ADD COLUMN IF NOT EXISTS "nfc_tag_id" TEXT,
  ADD COLUMN IF NOT EXISTS "rfid_tag_uid" TEXT,
  ADD COLUMN IF NOT EXISTS "tag_protocol" TEXT DEFAULT 'QR+RFID',
  ADD COLUMN IF NOT EXISTS "last_rfid_scan_at" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "rfid_scan_count" INTEGER NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS "waste_bins_qr_code_key" ON "waste_bins"("qr_code");
CREATE UNIQUE INDEX IF NOT EXISTS "waste_bins_nfc_tag_id_key" ON "waste_bins"("nfc_tag_id");
CREATE UNIQUE INDEX IF NOT EXISTS "waste_bins_rfid_tag_uid_key" ON "waste_bins"("rfid_tag_uid");

ALTER TABLE "waste_bin_readings"
  ADD COLUMN IF NOT EXISTS "scan_method" TEXT DEFAULT 'MANUAL',
  ADD COLUMN IF NOT EXISTS "scanned_tag_uid" TEXT;
