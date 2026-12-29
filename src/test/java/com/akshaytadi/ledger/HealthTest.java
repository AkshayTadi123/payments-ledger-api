package com.akshaytadi.ledger;

import org.junit.jupiter.api.Test;

class HealthTest extends IntegrationTest {

	@Test
	void healthIsUpWithTheDatabaseConnected() {
		client.get().uri("/actuator/health").exchange()
				.expectStatus().isOk()
				.expectBody().jsonPath("$.status").isEqualTo("UP");
	}

}
