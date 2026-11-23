@api
Feature: Events summary report API
  As an API automation engineer
  I want to verify the events summary endpoint
  So that event-type report responses are validated

  # Note: despite the Swagger doc saying this endpoint "does not require grouping parameters"
  # and not listing group_by at all, a valid group_by value is actually required.
  Scenario: Valid request grouped by event_type returns summary entries
    When I request events summary with the following query parameters:
      | group_by | event_type |
      | sid       | site-247   |
    Then the response status should be 200
    And the response body should contain event type summary entries

  # Note: the endpoint always groups by event_type regardless of which allowed group_by
  # value is passed - this documents that override rather than asserting it is a bug.
  Scenario: A different allowed group_by value is silently overridden to event_type
    When I request events summary with the following query parameters:
      | group_by | severity_level |
      | sid       | site-247        |
    Then the response status should be 200
    And the response body should contain event type summary entries

  Scenario: Missing group_by is rejected
    When I request events summary with the following query parameters:
      | sid | site-247 |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid group_by value is rejected
    When I request events summary with the following query parameters:
      | group_by | not_a_real_field |
      | sid       | site-247          |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a valid severity_level succeeds
    When I request events summary with the following query parameters:
      | group_by          | event_type |
      | sid                | site-247   |
      | severity_level[]   | H          |
    Then the response status should be 200

  Scenario: An invalid severity_level value is rejected
    When I request events summary with the following query parameters:
      | group_by          | event_type |
      | sid                | site-247   |
      | severity_level[]   | X          |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a valid direction succeeds
    When I request events summary with the following query parameters:
      | group_by    | event_type |
      | sid          | site-247   |
      | direction[]  | N          |
    Then the response status should be 200

  Scenario: An invalid direction value is rejected
    When I request events summary with the following query parameters:
      | group_by    | event_type |
      | sid          | site-247   |
      | direction[]  | Z          |
    Then the response status should be 422
    And the response body should contain an error message

  # Note: the Swagger doc says direction[] accepts "max 2 values", but a third value is
  # accepted without error - that limit is documented but not actually enforced.
  Scenario: More than the documented maximum of 2 direction values is still accepted
    When I request events summary with direction filters "N", "S", and "E"
    Then the response status should be 200

  Scenario: Filtering by a numeric day_of_the_week succeeds
    When I request events summary with the following query parameters:
      | group_by           | event_type |
      | sid                 | site-247   |
      | days_of_the_week[]  | 0          |
    Then the response status should be 200

  Scenario: Filtering by a named day_of_the_week succeeds
    When I request events summary with the following query parameters:
      | group_by           | event_type |
      | sid                 | site-247   |
      | days_of_the_week[]  | MON        |
    Then the response status should be 200

  Scenario: An invalid days_of_the_week value is rejected
    When I request events summary with the following query parameters:
      | group_by           | event_type |
      | sid                 | site-247   |
      | days_of_the_week[]  | FOO        |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a valid hour_of_the_day succeeds
    When I request events summary with the following query parameters:
      | group_by           | event_type |
      | sid                 | site-247   |
      | hours_of_the_day[]  | 21         |
    Then the response status should be 200

  Scenario: An invalid hours_of_the_day value is rejected
    When I request events summary with the following query parameters:
      | group_by           | event_type |
      | sid                 | site-247   |
      | hours_of_the_day[]  | 24         |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a speed range succeeds
    When I request events summary with the following query parameters:
      | group_by    | event_type |
      | sid          | site-247   |
      | speed[min]   | 10         |
      | speed[max]   | 50         |
    Then the response status should be 200

  # Note: unlike the counts/speeds report endpoints, an unknown sid is not rejected here -
  # it is accepted and simply filters to zero matching events.
  Scenario: An unknown sid still succeeds and filters to zero events
    When I request events summary with the following query parameters:
      | group_by | event_type |
      | sid       | site-000   |
    Then the response status should be 200

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request events summary without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request events summary without the X-FEClient-Key header
    Then the response status should be 401
