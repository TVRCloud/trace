PRAGMA foreign_keys=OFF;--> statement-breakpoint
CREATE TABLE `__new_account_cards` (
	`account_id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`network` text,
	`name_on_card` text,
	`last_four` text,
	`credit_line_id` text NOT NULL,
	`bill_together` integer DEFAULT false NOT NULL,
	`bill_day` integer,
	`due_day` integer,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`credit_line_id`) REFERENCES `credit_lines`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "account_cards_bill_day_check" CHECK("__new_account_cards"."bill_day" is null or "__new_account_cards"."bill_day" between 1 and 31),
	CONSTRAINT "account_cards_due_day_check" CHECK("__new_account_cards"."due_day" is null or "__new_account_cards"."due_day" between 1 and 31),
	CONSTRAINT "account_cards_last_four_check" CHECK("__new_account_cards"."last_four" is null or "__new_account_cards"."last_four" glob '[0-9][0-9][0-9][0-9]')
);
--> statement-breakpoint
INSERT INTO `__new_account_cards`("account_id", "user_id", "network", "name_on_card", "last_four", "credit_line_id", "bill_together", "bill_day", "due_day", "updated_at") SELECT "account_id", "user_id", "network", "name_on_card", "last_four", "credit_line_id", "bill_together", "bill_day", "due_day", "updated_at" FROM `account_cards`;--> statement-breakpoint
DROP TABLE `account_cards`;--> statement-breakpoint
ALTER TABLE `__new_account_cards` RENAME TO `account_cards`;--> statement-breakpoint
PRAGMA foreign_keys=ON;--> statement-breakpoint
CREATE INDEX `account_cards_user_idx` ON `account_cards` (`user_id`);--> statement-breakpoint
CREATE INDEX `account_cards_line_idx` ON `account_cards` (`credit_line_id`);