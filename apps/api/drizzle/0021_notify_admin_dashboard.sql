-- Admin dashboard (ADR 0021, ADR 0038). Backward compatible, ALTER and CREATE INDEX only: notifications.push_note is nullable (old
-- Workers never write or read it), announcements.urgent defaults to 0 (earlier sends read as not urgent), and the three
-- indexes only serve the new admin reads (sign-ups by day, pushes sent by day, inbox-only rows by day).
ALTER TABLE `notifications` ADD `push_note` text;--> statement-breakpoint
CREATE INDEX `notifications_sent_idx` ON `notifications` (`pushed_at`) WHERE push_state = 'sent';--> statement-breakpoint
CREATE INDEX `notifications_inbox_only_idx` ON `notifications` (`created_at`) WHERE push_state in ('skipped', 'failed');--> statement-breakpoint
ALTER TABLE `announcements` ADD `urgent` integer DEFAULT false NOT NULL;--> statement-breakpoint
CREATE INDEX `user_created_idx` ON `user` (`created_at`);