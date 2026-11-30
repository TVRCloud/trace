-- Credit lines (ADR 0028): a card's limit moves to a line the card belongs to.
-- Every existing card gets a line of its own (same id as the card's account), so
-- nothing changes for anyone until they link two cards. 0008 then makes the link
-- required and drops the card's own limit column.
CREATE TABLE `credit_lines` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`credit_limit` integer,
	`bill_day` integer,
	`due_day` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "credit_lines_limit_check" CHECK("credit_lines"."credit_limit" is null or "credit_lines"."credit_limit" > 0),
	CONSTRAINT "credit_lines_bill_day_check" CHECK("credit_lines"."bill_day" is null or "credit_lines"."bill_day" between 1 and 31),
	CONSTRAINT "credit_lines_due_day_check" CHECK("credit_lines"."due_day" is null or "credit_lines"."due_day" between 1 and 31)
);
--> statement-breakpoint
CREATE INDEX `credit_lines_user_idx` ON `credit_lines` (`user_id`);--> statement-breakpoint
ALTER TABLE `account_cards` ADD `credit_line_id` text REFERENCES credit_lines(id);--> statement-breakpoint
ALTER TABLE `account_cards` ADD `bill_together` integer DEFAULT false NOT NULL;--> statement-breakpoint
CREATE INDEX `account_cards_line_idx` ON `account_cards` (`credit_line_id`);--> statement-breakpoint
INSERT INTO `credit_lines` (`id`, `user_id`, `credit_limit`, `bill_day`, `due_day`, `created_at`, `updated_at`)
SELECT `account_id`, `user_id`, `credit_limit`, `bill_day`, `due_day`, `updated_at`, `updated_at` FROM `account_cards`;--> statement-breakpoint
UPDATE `account_cards` SET `credit_line_id` = `account_id`;
