-- The bank or provider behind an account (ADR 0028 amendment): an id from INSTITUTION_IDS in @trace/shared/institutions, or null.
ALTER TABLE `accounts` ADD `institution` text;--> statement-breakpoint
-- Backfill from the name, only for the clearest hints on bank, savings and card accounts; the rest stay null.
-- updated_at is left alone so no open form reads this as a change made on another device.
UPDATE `accounts` SET `institution` = CASE
    WHEN lower(`name`) LIKE '%hdfc%' THEN 'hdfc'
    WHEN lower(`name`) LIKE '%icici%' THEN 'icici'
    WHEN lower(`name`) LIKE '%sbi%' THEN 'sbi'
    WHEN lower(`name`) LIKE '%axis%' THEN 'axis'
    WHEN lower(`name`) LIKE '%kotak%' THEN 'kotak'
    WHEN lower(`name`) LIKE '%idfc%' THEN 'idfc'
    WHEN lower(`name`) LIKE '%indusind%' THEN 'indusind'
    WHEN lower(`name`) LIKE '%amex%' OR lower(`name`) LIKE '%american express%' THEN 'amex'
    WHEN lower(`name`) LIKE '%hsbc%' THEN 'hsbc'
  END
WHERE `type` IN ('bank', 'savings', 'credit_card') AND `institution` IS NULL;
