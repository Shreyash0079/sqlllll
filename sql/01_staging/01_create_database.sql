-- =============================================================
-- FILE: sql/01_staging/01_create_database.sql
-- PURPOSE: Create the database and staging schema
-- RUN THIS FIRST before any other script
-- =============================================================

-- Create the database (run this in psql connected to 'postgres' default db)
-- If the database already exists, skip this line
CREATE DATABASE ecommerce_dw;

-- Connect to the new database before running anything below
-- \c ecommerce_dw

-- Create two schemas:
--   'staging' holds the raw CSV data exactly as imported
--   'warehouse' holds the cleaned star schema
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS warehouse;

-- Confirm schemas exist
SELECT schema_name FROM information_schema.schemata
WHERE schema_name IN ('staging', 'warehouse');
