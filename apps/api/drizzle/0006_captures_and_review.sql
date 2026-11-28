CREATE TABLE `captures` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`channel` text NOT NULL,
	`sender` text,
	`package_name` text,
	`content_hash` text NOT NULL,
	`received_at` integer NOT NULL,
	`local_date` text NOT NULL,
	`parser_id` text NOT NULL,
	`parser_version` integer NOT NULL,
	`confidence` real NOT NULL,
	`type` text,
	`amount` integer,
	`currency` text,
	`last4` text,
	`instrument` text,
	`merchant` text,
	`ref` text,
	`bank_name` text,
	`balance` integer,
	`reason` text,
	`account_id` text,
	`transaction_id` text,
	`status` text NOT NULL,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE UNIQUE INDEX `captures_user_hash_uq` ON `captures` (`user_id`,`content_hash`);--> statement-breakpoint
CREATE INDEX `captures_user_status_idx` ON `captures` (`user_id`,`status`,`received_at`);--> statement-breakpoint
CREATE TABLE `category_rules` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`match` text NOT NULL,
	`category_id` text NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`category_id`) REFERENCES `categories`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE UNIQUE INDEX `category_rules_user_match_uq` ON `category_rules` (`user_id`,`match`);--> statement-breakpoint
ALTER TABLE `transactions` ADD `review_status` text;--> statement-breakpoint
ALTER TABLE `transactions` ADD `capture_id` text;--> statement-breakpoint
CREATE INDEX `transactions_user_review_idx` ON `transactions` (`user_id`,`review_status`) WHERE review_status is not null and deleted_at is null;