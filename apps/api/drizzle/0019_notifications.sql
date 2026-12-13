-- Notifications release 1, the inbox (ADR 0038). CREATE only. notifications is filled by the notifications cron;
-- (user_id, dedupe_key) is unique so a repeat makes one row. user_settings_timezone_idx lets the cron find people by zone.
CREATE TABLE `notification_settings` (
	`user_id` text PRIMARY KEY NOT NULL,
	`bill_due` integer DEFAULT true NOT NULL,
	`budget_near` integer DEFAULT true NOT NULL,
	`budget_over` integer DEFAULT true NOT NULL,
	`review_digest` integer DEFAULT true NOT NULL,
	`weekly_recap` integer DEFAULT true NOT NULL,
	`quiet_start` integer DEFAULT 1320 NOT NULL,
	`quiet_end` integer DEFAULT 480 NOT NULL,
	`show_amounts` integer DEFAULT false NOT NULL,
	`updated_at` integer DEFAULT 0 NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `notifications` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`kind` text NOT NULL,
	`dedupe_key` text NOT NULL,
	`title` text NOT NULL,
	`body` text NOT NULL,
	`link` text NOT NULL,
	`data` text,
	`created_at` integer NOT NULL,
	`read_at` integer,
	`deleted_at` integer,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE UNIQUE INDEX `notifications_user_dedupe_uq` ON `notifications` (`user_id`,`dedupe_key`);--> statement-breakpoint
CREATE INDEX `notifications_user_created_idx` ON `notifications` (`user_id`,`created_at`,`id`);--> statement-breakpoint
CREATE INDEX `notifications_user_unread_idx` ON `notifications` (`user_id`) WHERE read_at is null and deleted_at is null;--> statement-breakpoint
CREATE INDEX `user_settings_timezone_idx` ON `user_settings` (`timezone`);