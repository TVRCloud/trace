-- Notifications release 2, Android push and admin announcements (ADR 0038). Backward compatible: the notifications columns are
-- nullable or default to skipped (rows made before push are never pushed), notification_settings.announcement defaults to on,
-- and the new tables are only used by the new Worker.
CREATE TABLE `announcements` (
	`id` text PRIMARY KEY NOT NULL,
	`title` text NOT NULL,
	`body` text NOT NULL,
	`link` text,
	`audience` text NOT NULL,
	`recipients` integer NOT NULL,
	`created_by` text,
	`created_at` integer NOT NULL
);
--> statement-breakpoint
CREATE INDEX `announcements_created_idx` ON `announcements` (`created_at`,`id`);--> statement-breakpoint
CREATE TABLE `push_endpoints` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`session_id` text NOT NULL,
	`kind` text NOT NULL,
	`token` text NOT NULL,
	`p256dh` text,
	`auth` text,
	`label` text,
	`created_at` integer NOT NULL,
	`last_seen_at` integer NOT NULL,
	`fail_count` integer DEFAULT 0 NOT NULL,
	`summary_at` integer,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`session_id`) REFERENCES `session`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE UNIQUE INDEX `push_endpoints_kind_token_uq` ON `push_endpoints` (`kind`,`token`);--> statement-breakpoint
CREATE INDEX `push_endpoints_user_idx` ON `push_endpoints` (`user_id`);--> statement-breakpoint
CREATE INDEX `push_endpoints_session_idx` ON `push_endpoints` (`session_id`);--> statement-breakpoint
CREATE INDEX `push_endpoints_seen_idx` ON `push_endpoints` (`last_seen_at`);--> statement-breakpoint
CREATE TABLE `push_state` (
	`id` integer PRIMARY KEY NOT NULL,
	`access_token` text NOT NULL,
	`expires_at` integer NOT NULL,
	CONSTRAINT "push_state_single_row" CHECK(id = 1)
);
--> statement-breakpoint
ALTER TABLE `notification_settings` ADD `announcement` integer DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE `notifications` ADD `deliver_after` integer;--> statement-breakpoint
ALTER TABLE `notifications` ADD `pushed_at` integer;--> statement-breakpoint
ALTER TABLE `notifications` ADD `push_state` text DEFAULT 'skipped' NOT NULL;--> statement-breakpoint
CREATE INDEX `notifications_announcement_idx` ON `notifications` (`dedupe_key`) WHERE kind = 'announcement';--> statement-breakpoint
CREATE INDEX `notifications_push_queue_idx` ON `notifications` (`deliver_after`,`id`) WHERE push_state = 'pending';