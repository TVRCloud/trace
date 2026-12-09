CREATE TABLE `recurring_series` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`type` text NOT NULL,
	`amount` integer NOT NULL,
	`account_id` text NOT NULL,
	`to_account_id` text,
	`category_id` text,
	`payee` text,
	`note` text,
	`every` integer DEFAULT 1 NOT NULL,
	`unit` text NOT NULL,
	`start_date` text NOT NULL,
	`end_date` text,
	`next_index` integer DEFAULT 0 NOT NULL,
	`next_due` text,
	`auto_post` integer DEFAULT false NOT NULL,
	`paused_at` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`deleted_at` integer,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE no action,
	FOREIGN KEY (`to_account_id`) REFERENCES `accounts`(`id`) ON UPDATE no action ON DELETE no action,
	FOREIGN KEY (`category_id`) REFERENCES `categories`(`id`) ON UPDATE no action ON DELETE no action,
	CONSTRAINT "recurring_amount_check" CHECK("recurring_series"."amount" > 0),
	CONSTRAINT "recurring_every_check" CHECK("recurring_series"."every" between 1 and 365),
	CONSTRAINT "recurring_next_due_check" CHECK("recurring_series"."next_due" is null or "recurring_series"."next_due" glob '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
	CONSTRAINT "recurring_shape_check" CHECK(("recurring_series"."type" = 'transfer' and "recurring_series"."to_account_id" is not null and "recurring_series"."to_account_id" <> "recurring_series"."account_id" and "recurring_series"."category_id" is null)
        or ("recurring_series"."type" <> 'transfer' and "recurring_series"."to_account_id" is null and "recurring_series"."category_id" is not null))
);
--> statement-breakpoint
CREATE INDEX `recurring_user_due_idx` ON `recurring_series` (`user_id`,`deleted_at`,`next_due`);--> statement-breakpoint
CREATE INDEX `recurring_auto_due_idx` ON `recurring_series` (`next_due`) WHERE auto_post = 1 and paused_at is null and deleted_at is null;--> statement-breakpoint
ALTER TABLE `transactions` ADD `recurring_id` text;--> statement-breakpoint
ALTER TABLE `transactions` ADD `recurring_date` text;--> statement-breakpoint
CREATE UNIQUE INDEX `transactions_recurring_uq` ON `transactions` (`recurring_id`,`recurring_date`) WHERE recurring_id is not null;