# Payments Ledger API

A REST API that moves money between accounts using double-entry bookkeeping. It is designed to stay correct when requests are retried, run at the same time, or fail partway through.

**Stack:** Java 25, Spring Boot, PostgreSQL, Docker, Testcontainers, AWS (ECS Fargate, RDS)

## Status

In progress.

- [ ] Accounts, deposits and transfers
- [ ] Idempotency keys
- [ ] Concurrency tests
- [ ] Signed webhooks
- [ ] AWS deployment and load test

## Design

- **Double-entry:** every transaction writes a matching debit and credit, and entries are never edited or deleted.
- **No overdrafts or deadlocks:** a transfer locks both account rows, always in the same order.
- **Safe retries:** an `Idempotency-Key` header means a repeated request moves money only once.
- **Reliable webhooks:** events are saved in the same database transaction as the transfer, then signed with HMAC and sent by a background worker. Delivery is at least once, so receivers should ignore repeated event IDs.

## Run it

You need Java 25 and Docker.

```bash
docker compose up -d
API_KEY=dev-key ./mvnw spring-boot:run
```

Send a transfer. Amounts are in cents, so this moves $30.00:

```bash
curl -X POST http://localhost:8080/v1/transfers \
  -H "Authorization: Bearer dev-key" \
  -H "Idempotency-Key: $(uuidgen)" \
  -H "Content-Type: application/json" \
  -d '{"fromAccountId": "<account-id>", "toAccountId": "<account-id>", "amount": 3000}'
```

Run the tests:

```bash
./mvnw test
```