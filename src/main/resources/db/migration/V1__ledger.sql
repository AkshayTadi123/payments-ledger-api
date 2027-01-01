CREATE TABLE accounts (
  id          UUID PRIMARY KEY,
  name        TEXT        NOT NULL,
  type        TEXT        NOT NULL CHECK (type IN ('ASSET', 'LIABILITY')),
  currency    TEXT        NOT NULL CHECK (currency IN ('CAD', 'USD')),
  balance     BIGINT      NOT NULL DEFAULT 0 CHECK (balance >= 0),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX one_cash_account_per_currency ON accounts (currency) WHERE type = 'ASSET';

CREATE TABLE ledger_transactions (
  id          UUID PRIMARY KEY,
  type        TEXT        NOT NULL CHECK (type IN ('DEPOSIT', 'TRANSFER')),
  currency    TEXT        NOT NULL CHECK (currency IN ('CAD', 'USD')),
  amount      BIGINT      NOT NULL CHECK (amount > 0),
  description TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE entries (
  id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  transaction_id  UUID  NOT NULL,
  account_id  UUID  NOT NULL,
  direction    TEXT        NOT NULL CHECK (direction IN ('DEBIT', 'CREDIT')),
  amount      BIGINT      NOT NULL CHECK (amount > 0),
  balance_after BIGINT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  FOREIGN KEY (transaction_id) REFERENCES ledger_transactions(id),
  FOREIGN KEY (account_id) REFERENCES accounts(id)
);
CREATE INDEX entries_by_account ON entries (account_id, id DESC);
CREATE INDEX entries_by_transaction ON entries (transaction_id);

-- Entries and transactions are append-only.
CREATE FUNCTION reject_mutation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION '% is append-only', TG_TABLE_NAME;
END $$;
CREATE TRIGGER entries_append_only BEFORE UPDATE OR DELETE ON entries
  FOR EACH ROW EXECUTE FUNCTION reject_mutation();
CREATE TRIGGER ledger_transactions_append_only BEFORE UPDATE OR DELETE ON ledger_transactions
  FOR EACH ROW EXECUTE FUNCTION reject_mutation();

-- Each transaction's debits equal its credits. Checked at commit, after all entries are in.
CREATE FUNCTION check_transaction_balanced() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (SELECT sum(CASE WHEN direction = 'DEBIT' THEN amount ELSE -amount END)
      FROM entries
     WHERE transaction_id = NEW.transaction_id) <> 0 THEN
    RAISE EXCEPTION 'transaction % is not balanced', NEW.transaction_id;
  END IF;
  RETURN NULL;
END $$;
CREATE CONSTRAINT TRIGGER entries_balanced AFTER INSERT ON entries
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION check_transaction_balanced();

INSERT INTO accounts (id, name, type, currency) VALUES
  ('00000000-0000-0000-0000-000000000001', 'Platform cash CAD', 'ASSET', 'CAD'),
  ('00000000-0000-0000-0000-000000000002', 'Platform cash USD', 'ASSET', 'USD');
