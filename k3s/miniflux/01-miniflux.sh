#!/bin/sh
set -eu

psql --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" --set ON_ERROR_STOP=1 <<'SQL'
\getenv app_password MINIFLUX_DB_PASSWORD
CREATE ROLE miniflux LOGIN PASSWORD :'app_password';
CREATE DATABASE miniflux OWNER miniflux;
SQL
