#!/bin/bash
set -e

psql -v ON_ERROR_STOP=1 \
    -v db_name="$POSTGRES_DB" \
    -v airflow_user="$AIRFLOW_USER" \
    -v airflow_password="$AIRFLOW_PASSWORD" \
    -v mb_db_user="$MB_DB_USER" \
    -v mb_db_password="$MB_DB_PASSWORD" \
    --username "$POSTGRES_USER" \
    --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE USER :"airflow_user" WITH PASSWORD :'airflow_password';
    GRANT ALL PRIVILEGES ON DATABASE :"db_name" TO :"airflow_user";

    CREATE USER :"mb_db_user" WITH PASSWORD :'mb_db_password';
    GRANT ALL PRIVILEGES ON DATABASE :"db_name" TO :"mb_db_user";
EOSQL