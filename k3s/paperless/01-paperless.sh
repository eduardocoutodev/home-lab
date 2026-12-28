#!/bin/sh
set -eu

psql --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" --set ON_ERROR_STOP=1 <<'SQL'
\getenv app_password PAPERLESS_DB_PASSWORD
CREATE ROLE paperless LOGIN PASSWORD :'app_password';
CREATE DATABASE paperless OWNER paperless;
SQL
