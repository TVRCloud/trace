CREATE TABLE `account_balances` (
	`account_id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`delta` integer DEFAULT 0 NOT NULL,
	`n` integer DEFAULT 0 NOT NULL,
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE INDEX `account_balances_user_idx` ON `account_balances` (`user_id`);--> statement-breakpoint
DROP INDEX `capture_formats_count_idx`;--> statement-breakpoint
DROP INDEX `recurring_auto_due_idx`;--> statement-breakpoint
ALTER TABLE `recurring_series` ADD `blocked_reason` text;--> statement-breakpoint
CREATE INDEX `recurring_auto_due_idx` ON `recurring_series` (`next_due`,`id`) WHERE auto_post = 1 and paused_at is null and deleted_at is null and blocked_reason is null;