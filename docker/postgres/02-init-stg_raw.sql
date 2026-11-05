\c retail

CREATE SCHEMA IF NOT EXISTS stg_raw;
CREATE SCHEMA IF NOT EXISTS marts;

CREATE TABLE IF NOT EXISTS stg_raw.emails (
    raw_id          SERIAL PRIMARY KEY,
    message_id      VARCHAR(16) UNIQUE NOT NULL,
    sender_email    TEXT NOT NULL,
    received_at     TIMESTAMP NOT NULL,
    payload_data    TEXT NOT NULL,
    loaded_at       TIMESTAMP DEFAULT now(),
    parse_status    NUMERIC(1) DEFAULT 0, -- 0 - new / 1 - parsed / -1 - error
    parsed_at       TIMESTAMP
);

CREATE TABLE IF NOT EXISTS stg_raw.email_errors (
    raw_id          SERIAL PRIMARY KEY,
    message_id      VARCHAR(16) NOT NULL,
    created_at      TIMESTAMP DEFAULT now(),
    traceback       TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS stg_raw.receipts (
    raw_id          SERIAL PRIMARY KEY,
    message_id      VARCHAR(16) UNIQUE NOT NULL,
    receipt_id      VARCHAR(8) NOT NULL,
    date_purchase   TIMESTAMP NOT NULL,
    total_sum       DECIMAL(8,2) NOT NULL,
    store_json      JSONB NOT NULL,
    items_json      JSONB NOT NULL,
    loaded_at       TIMESTAMP DEFAULT now()
);

CREATE INDEX idx_stg_emails_msg_id ON stg_raw.emails(message_id);
CREATE INDEX idx_stg_receipts_rec_id_dt ON stg_raw.receipts(receipt_id, date_purchase);

GRANT ALL PRIVILEGES ON SCHEMA stg_raw TO airflow;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA stg_raw TO airflow;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA stg_raw TO airflow;
ALTER DEFAULT PRIVILEGES IN SCHEMA stg_raw GRANT SELECT, INSERT, UPDATE ON TABLES TO airflow;
ALTER DEFAULT PRIVILEGES IN SCHEMA stg_raw GRANT USAGE, SELECT ON SEQUENCES TO airflow;

GRANT USAGE ON SCHEMA marts TO metabase;
GRANT SELECT ON ALL TABLES IN SCHEMA marts TO metabase;
ALTER DEFAULT PRIVILEGES IN SCHEMA marts GRANT SELECT ON TABLES TO metabase;