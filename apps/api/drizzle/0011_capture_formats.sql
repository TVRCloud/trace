CREATE TABLE `capture_formats` (
	`id` text PRIMARY KEY NOT NULL,
	`sender` text NOT NULL,
	`channel` text NOT NULL,
	`parser_id` text NOT NULL,
	`parser_version` integer NOT NULL,
	`reason` text NOT NULL,
	`format` text NOT NULL,
	`count` integer DEFAULT 1 NOT NULL,
	`first_seen_at` integer NOT NULL,
	`last_seen_at` integer NOT NULL
);
--> statement-breakpoint
CREATE INDEX `capture_formats_count_idx` ON `capture_formats` (`count`);