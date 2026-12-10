-- Recurring cron (ADR 0029): consecutive failed posts per series; the third blocks it as 'failed', a success resets it.
ALTER TABLE `recurring_series` ADD `fail_count` integer DEFAULT 0 NOT NULL;
