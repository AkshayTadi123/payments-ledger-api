package com.akshaytadi.ledger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

/** Checks the rules the database enforces by itself. Each test is rolled back. */
@Transactional
class LedgerSchemaTest extends IntegrationTest {

	private static final UUID CASH_CAD = UUID.fromString("00000000-0000-0000-0000-000000000001");

	@Autowired
	private JdbcClient jdbc;

	@Autowired
	private TransactionTemplate transactionTemplate;

	@Test
	void hasOnePlatformCashAccountPerCurrency() {
		List<String> currencies = jdbc.sql("SELECT currency FROM accounts WHERE type = 'ASSET' ORDER BY currency")
				.query(String.class).list();

		assertThat(currencies).containsExactly("CAD", "USD");
	}

	@Test
	void storesATransactionWithItsEntries() {
		UUID customer = insertCustomer();
		UUID transaction = insertTransaction("DEPOSIT", 500);
		insertEntry(transaction, CASH_CAD, "DEBIT", 500);
		insertEntry(transaction, customer, "CREDIT", 500);

		List<String> directions = jdbc.sql("SELECT direction FROM entries WHERE transaction_id = :id ORDER BY id")
				.param("id", transaction).query(String.class).list();

		assertThat(directions).containsExactly("DEBIT", "CREDIT");
	}

	@Test
	void rejectsATransactionWithAnUnknownType() {
		assertThatThrownBy(() -> insertTransaction("REFUND", 500))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("type_check");
	}

	@Test
	void rejectsATransactionWithAZeroAmount() {
		assertThatThrownBy(() -> insertTransaction("DEPOSIT", 0))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("amount_check");
	}

	@Test
	void rejectsAnEntryWithAnUnknownDirection() {
		UUID transaction = insertTransaction("DEPOSIT", 500);

		assertThatThrownBy(() -> insertEntry(transaction, CASH_CAD, "SIDEWAYS", 500))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("direction_check");
	}

	@Test
	void rejectsAnEntryWithANegativeAmount() {
		UUID transaction = insertTransaction("DEPOSIT", 500);

		assertThatThrownBy(() -> insertEntry(transaction, CASH_CAD, "DEBIT", -500))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("amount_check");
	}

	@Test
	void rejectsAnEntryForAMissingTransaction() {
		assertThatThrownBy(() -> insertEntry(UUID.randomUUID(), CASH_CAD, "DEBIT", 500))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("transaction_id_fkey");
	}

	@Test
	void rejectsAnEntryForAMissingAccount() {
		UUID transaction = insertTransaction("DEPOSIT", 500);

		assertThatThrownBy(() -> insertEntry(transaction, UUID.randomUUID(), "DEBIT", 500))
				.isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("account_id_fkey");
	}

	@Test
	void rejectsUpdatingAnEntry() {
		insertEntry(insertTransaction("DEPOSIT", 500), CASH_CAD, "DEBIT", 500);

		assertThatThrownBy(() -> jdbc.sql("UPDATE entries SET amount = 1").update())
				.hasMessageContaining("entries is append-only");
	}

	@Test
	void rejectsDeletingAnEntry() {
		insertEntry(insertTransaction("DEPOSIT", 500), CASH_CAD, "DEBIT", 500);

		assertThatThrownBy(() -> jdbc.sql("DELETE FROM entries").update())
				.hasMessageContaining("entries is append-only");
	}

	@Test
	void rejectsUpdatingATransaction() {
		insertTransaction("DEPOSIT", 500);

		assertThatThrownBy(() -> jdbc.sql("UPDATE ledger_transactions SET amount = 1").update())
				.hasMessageContaining("ledger_transactions is append-only");
	}

	@Test
	void rejectsDeletingATransaction() {
		insertTransaction("DEPOSIT", 500);

		assertThatThrownBy(() -> jdbc.sql("DELETE FROM ledger_transactions").update())
				.hasMessageContaining("ledger_transactions is append-only");
	}

	@Test
	@Transactional(propagation = Propagation.NOT_SUPPORTED) // needs a real commit, which then fails
	void rejectsAOneSidedTransactionAtCommit() {
		assertThatThrownBy(() -> transactionTemplate.executeWithoutResult(
				status -> insertEntry(insertTransaction("DEPOSIT", 500), CASH_CAD, "DEBIT", 500)))
				.hasStackTraceContaining("is not balanced");
	}

	@Test
	void rejectsATransactionWhoseDebitsAndCreditsDiffer() {
		UUID transaction = insertTransaction("DEPOSIT", 500);
		insertEntry(transaction, CASH_CAD, "DEBIT", 500);
		insertEntry(transaction, insertCustomer(), "CREDIT", 300);

		assertThatThrownBy(this::runCommitChecks).hasMessageContaining("is not balanced");
	}

	@Test
	void acceptsABalancedTransaction() {
		UUID transaction = insertTransaction("DEPOSIT", 500);
		insertEntry(transaction, CASH_CAD, "DEBIT", 500);
		insertEntry(transaction, insertCustomer(), "CREDIT", 500);

		runCommitChecks();
	}

	/** Runs the checks that normally wait for the commit, so the test can still roll back. */
	private void runCommitChecks() {
		jdbc.sql("SET CONSTRAINTS ALL IMMEDIATE").update();
	}

	private UUID insertCustomer() {
		UUID id = UUID.randomUUID();
		jdbc.sql("INSERT INTO accounts (id, name, type, currency) VALUES (:id, 'Alice', 'LIABILITY', 'CAD')")
				.param("id", id).update();
		return id;
	}

	private UUID insertTransaction(String type, long amount) {
		UUID id = UUID.randomUUID();
		jdbc.sql("INSERT INTO ledger_transactions (id, type, currency, amount) VALUES (:id, :type, 'CAD', :amount)")
				.param("id", id).param("type", type).param("amount", amount).update();
		return id;
	}

	private void insertEntry(UUID transaction, UUID account, String direction, long amount) {
		jdbc.sql("""
				INSERT INTO entries (transaction_id, account_id, direction, amount, balance_after)
				VALUES (:transaction, :account, :direction, :amount, 500)
				""")
				.param("transaction", transaction).param("account", account)
				.param("direction", direction).param("amount", amount).update();
	}

}
