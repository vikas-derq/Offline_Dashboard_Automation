@api
Feature: Events grouped report API
  As an API automation engineer
  I want to verify the events grouped report endpoint
  So that flexible event aggregation responses are validated

  Scenario: Valid request groups by event_type with the default count aggregation
    When I request grouped events with the following query parameters:
      | group_by | event_type |
      | sid       | site-247   |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation should be "count"
    And the response body should contain entries grouped by "event_type"

  # Matches the Swagger doc's documented 200 example: "60min bucket grouping with avg_daily"
  Scenario: 60min bucket grouping with avg_daily aggregation succeeds
    When I request grouped events with the following query parameters:
      | group_by    | 60min_bucket |
      | aggregation  | avg_daily     |
      | sid          | site-247      |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation should be "avg_daily"
    And the response body should contain entries grouped by "60min_bucket"

  Scenario: Missing group_by is rejected
    When I request grouped events with the following query parameters:
      | sid | site-247 |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid group_by value is rejected
    When I request grouped events with the following query parameters:
      | group_by | not_a_real_field |
      | sid       | site-247          |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid aggregation value is rejected
    When I request grouped events with the following query parameters:
      | group_by    | event_type |
      | aggregation  | median      |
      | sid          | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: sum aggregation without an aggregation_field is rejected
    When I request grouped events with the following query parameters:
      | group_by    | event_type |
      | aggregation  | sum         |
      | sid          | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: avg aggregation without an aggregation_field is rejected
    When I request grouped events with the following query parameters:
      | group_by    | event_type |
      | aggregation  | avg         |
      | sid          | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: avg aggregation with a valid aggregation_field succeeds
    When I request grouped events with the following query parameters:
      | group_by          | event_type |
      | aggregation        | avg         |
      | aggregation_field  | speed       |
      | sid                | site-247    |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation_field should be "speed"
    And the response body should contain entries grouped by "event_type"

  Scenario: sum aggregation with a valid aggregation_field succeeds
    When I request grouped events with the following query parameters:
      | group_by          | event_type |
      | aggregation        | sum         |
      | aggregation_field  | speed       |
      | sid                | site-247    |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation_field should be "speed"
    And the response body should contain entries grouped by "event_type"

  Scenario: An invalid aggregation_field value is rejected
    When I request grouped events with the following query parameters:
      | group_by          | event_type |
      | aggregation        | avg         |
      | aggregation_field  | not_a_field |
      | sid                | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A valid group_timestamp_field is honored
    When I request grouped events with the following query parameters:
      | group_by             | event_type      |
      | group_timestamp_field | site_timestamp  |
      | sid                   | site-247        |
    Then the response status should be 200
    And the response body's meta.grouping.group_timestamp_field should be "site_timestamp"

  # Note: unlike group_by/aggregation/aggregation_field, an invalid group_timestamp_field
  # is not rejected - it is silently ignored and the default "timestamp" is used instead.
  Scenario: An invalid group_timestamp_field silently falls back to the default
    When I request grouped events with the following query parameters:
      | group_by             | event_type |
      | group_timestamp_field | bogus       |
      | sid                   | site-247    |
    Then the response status should be 200
    And the response body's meta.grouping.group_timestamp_field should be "timestamp"

  Scenario: Pagination with per_page limits the returned entries
    When I request grouped events with the following query parameters:
      | group_by    | event_type |
      | sid          | site-247    |
      | page_number  | 1           |
      | per_page     | 2           |
    Then the response status should be 200
    And the response body's meta.pagination.per_page should be 2

  Scenario: Filtering by a valid severity_level succeeds
    When I request grouped events with the following query parameters:
      | group_by          | event_type |
      | sid                | site-247   |
      | severity_level[]   | H          |
    Then the response status should be 200

  Scenario: An invalid severity_level value is rejected
    When I request grouped events with the following query parameters:
      | group_by          | event_type |
      | sid                | site-247   |
      | severity_level[]   | X          |
    Then the response status should be 422
    And the response body should contain an error message

  # Note: unlike the counts/speeds report endpoints, an unknown sid is not rejected here -
  # it is accepted and simply filters to zero matching events.
  Scenario: An unknown sid still succeeds and filters to zero events
    When I request grouped events with the following query parameters:
      | group_by | event_type |
      | sid       | site-000   |
    Then the response status should be 200

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request grouped events without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request grouped events without the X-FEClient-Key header
    Then the response status should be 401
