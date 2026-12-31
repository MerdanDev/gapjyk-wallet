CREATE TABLE "budgets" ("category_uuid" TEXT NOT NULL, "limit_cents" INTEGER NOT NULL, "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, "position" INTEGER NOT NULL, PRIMARY KEY ("category_uuid"));
CREATE TABLE "categories" ("uuid" TEXT NOT NULL, "name" TEXT NOT NULL, "name_key" TEXT NULL, "type" TEXT NOT NULL, "color_code" INTEGER NULL, "icon_code" INTEGER NULL, "parent_uuid" TEXT NULL, "archived" INTEGER NOT NULL DEFAULT 0 CHECK ("archived" IN (0, 1)), "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, "position" INTEGER NOT NULL, PRIMARY KEY ("uuid"));
CREATE TABLE "deleted_entries" ("uuid" TEXT NOT NULL, "deleted_at" TEXT NOT NULL, PRIMARY KEY ("uuid"));
CREATE TABLE "entries" ("uuid" TEXT NOT NULL, "amount_cents" INTEGER NOT NULL, "description" TEXT NULL, "category_uuid" TEXT NULL, "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, "edited_at" TEXT NULL, "receipt_image" TEXT NULL, "position" INTEGER NOT NULL, PRIMARY KEY ("uuid"));
CREATE TABLE "recurring_entries" ("uuid" TEXT NOT NULL, "amount_cents" INTEGER NOT NULL, "description" TEXT NULL, "category_uuid" TEXT NULL, "repeats" TEXT NOT NULL, "anchor_at" TEXT NOT NULL, "next_at" TEXT NOT NULL, "paused" INTEGER NOT NULL CHECK ("paused" IN (0, 1)), "deleted" INTEGER NOT NULL CHECK ("deleted" IN (0, 1)), "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, "position" INTEGER NOT NULL, PRIMARY KEY ("uuid"));
CREATE INDEX entries_category_uuid ON entries (category_uuid);
CREATE INDEX entries_updated_at ON entries (updated_at);
PRAGMA user_version = 6;
