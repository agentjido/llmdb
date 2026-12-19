@covers:llmdb.pricing.I1
Feature: Apply a batch discount once and require enough context to determine the price

  @scenario:batch
  Scenario: Apply the batch discount once
    Given input costs USD 4 per million tokens
    And the batch discount is 50 percent
    When a caller requests a batch price
    Then input costs USD 2 per million tokens
    And the batch modifier appears once

  @scenario:sync
  Scenario: Keep the base price for synchronous requests
    Given input costs USD 4 per million tokens
    When a caller requests a synchronous price
    Then input costs USD 4 per million tokens
    And no modifier applies

  @scenario:unknown_api
  Scenario: Reject missing context
    Given the price depends on the API
    When a caller omits the API
    Then the result identifies api as missing context
