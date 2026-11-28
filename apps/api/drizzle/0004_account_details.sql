-- Accounts: two more types (savings, investment), card details and bank-message
-- digits. D1 ignores PRAGMA foreign_keys; defer_foreign_keys lets the table
-- rebuild run while transactions still reference accounts.
PRAGMA defer_foreign_keys = on;--> statement-breakpoint
CREATE TABLE `__new_accounts` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`name` text NOT NULL,
	`type` text NOT NULL,
	`opening_balance` integer DEFAULT 0 NOT NULL,
	`color` text,
	`icon` text,
	`sort_order` integer DEFAULT 0 NOT NULL,
	`archived_at` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`deleted_at` integer,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "accounts_type_check" CHECK("__new_accounts"."type" in ('bank', 'cash', 'wallet', 'savings', 'investment', 'credit_card'))
);
--> statement-breakpoint
INSERT INTO `__new_accounts`("id", "user_id", "name", "type", "opening_balance", "color", "icon", "sort_order", "archived_at", "created_at", "updated_at", "deleted_at") SELECT "id", "user_id", "name", "type", "opening_balance", "color", "icon", "sort_order", "archived_at", "created_at", "updated_at", "deleted_at" FROM `accounts`;--> statement-breakpoint
DROP TABLE `accounts`;--> statement-breakpoint
ALTER TABLE `__new_accounts` RENAME TO `accounts`;--> statement-breakpoint
CREATE INDEX `accounts_user_order_idx` ON `accounts` (`user_id`,`deleted_at`,`sort_order`);--> statement-breakpoint
CREATE INDEX `accounts_user_updated_idx` ON `accounts` (`user_id`,`updated_at`);--> statement-breakpoint
PRAGMA defer_foreign_keys = off;--> statement-breakpoint
CREATE TABLE `account_cards` (
	`account_id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`network` text,
	`name_on_card` text,
	`last_four` text,
	`credit_limit` integer,
	`bill_day` integer,
	`due_day` integer,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "account_cards_limit_check" CHECK("account_cards"."credit_limit" is null or "account_cards"."credit_limit" > 0),
	CONSTRAINT "account_cards_bill_day_check" CHECK("account_cards"."bill_day" is null or "account_cards"."bill_day" between 1 and 31),
	CONSTRAINT "account_cards_due_day_check" CHECK("account_cards"."due_day" is null or "account_cards"."due_day" between 1 and 31),
	CONSTRAINT "account_cards_last_four_check" CHECK("account_cards"."last_four" is null or "account_cards"."last_four" glob '[0-9][0-9][0-9][0-9]')
);
--> statement-breakpoint
CREATE INDEX `account_cards_user_idx` ON `account_cards` (`user_id`);--> statement-breakpoint
CREATE TABLE `account_match_digits` (
	`account_id` text NOT NULL,
	`user_id` text NOT NULL,
	`digits` text NOT NULL,
	PRIMARY KEY(`account_id`, `digits`),
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "account_match_digits_check" CHECK("account_match_digits"."digits" glob '[0-9][0-9][0-9][0-9]')
);
--> statement-breakpoint
CREATE INDEX `account_match_digits_user_idx` ON `account_match_digits` (`user_id`,`digits`);
