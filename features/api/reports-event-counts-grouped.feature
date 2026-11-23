@api
Feature: Event counts grouped report API
  As an API automation engineer
  I want to verify the grouped event counts endpoint
  So that aggregated event-count report responses are validated

  Scenario: Valid request groups by class_type with the default count aggregation
    When I request grouped event counts with the following query parameters:
      | group_by | class_type |
      | sid       | site-247   |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation should be "count"
    And the response body should contain entries grouped by "class_type"

  Scenario: Grouping by camera_moved succeeds
    When I request grouped event counts with the following query parameters:
      | group_by | camera_moved |
      | sid       | site-247      |
    Then the response status should be 200
    And the response body should contain entries grouped by "camera_moved"

  Scenario: 60min bucket grouping with avg_daily aggregation succeeds
    When I request grouped event counts with the following query parameters:
      | group_by    | 60min_bucket |
      | aggregation  | avg_daily     |
      | sid          | site-247      |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation should be "avg_daily"
    And the response body should contain entries grouped by "60min_bucket"

  Scenario: Missing group_by is rejected
    When I request grouped event counts with the following query parameters:
      | sid | site-247 |
    Then the response status should be 422
    And the response body should contain an error message

  # Note: event_type is valid for events_grouped but is not an allowed group_by value here -
  # this endpoint groups by count-oriented fields (class_type, camera_moved, etc.) instead.
  Scenario: A group_by value that is only valid on the events_grouped endpoint is rejected here
    When I request grouped event counts with the following query parameters:
      | group_by | event_type |
      | sid       | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: sum aggregation without an aggregation_field is rejected
    When I request grouped event counts with the following query parameters:
      | group_by    | class_type |
      | aggregation  | sum         |
      | sid          | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: sum aggregation with a valid aggregation_field succeeds
    When I request grouped event counts with the following query parameters:
      | group_by          | class_type   |
      | aggregation        | sum           |
      | aggregation_field  | waiting_time  |
      | sid                | site-247      |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation_field should be "waiting_time"
    And the response body should contain entries grouped by "class_type"

  Scenario: avg aggregation with a valid aggregation_field succeeds
    When I request grouped event counts with the following query parameters:
      | group_by          | class_type |
      | aggregation        | avg         |
      | aggregation_field  | avg_speed   |
      | sid                | site-247    |
    Then the response status should be 200
    And the response body's meta.grouping.aggregation_field should be "avg_speed"
    And the response body should contain entries grouped by "class_type"

  # Note: "speed" is a valid aggregation_field on events_grouped but not here - this
  # endpoint only allows waiting_time and avg_speed.
  Scenario: An aggregation_field valid only on events_grouped is rejected here
    When I request grouped event counts with the following query parameters:
      | group_by          | class_type |
      | aggregation        | avg         |
      | aggregation_field  | speed       |
      | sid                | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid aggregation value is rejected
    When I request grouped event counts with the following query parameters:
      | group_by    | class_type |
      | aggregation  | median      |
      | sid          | site-247    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a valid class_type succeeds
    When I request grouped event counts with the following query parameters:
      | group_by       | class_type |
      | sid             | site-247   |
      | class_type[]    | vehicle     |
    Then the response status should be 200

  Scenario: An invalid class_type value is rejected
    When I request grouped event counts with the following query parameters:
      | group_by       | class_type |
      | sid             | site-247   |
      | class_type[]    | airplane    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by camera_moved=false succeeds
    When I request grouped event counts with the following query parameters:
      | group_by       | class_type |
      | sid             | site-247   |
      | camera_moved    | false       |
    Then the response status should be 200

  Scenario: An invalid camera_moved value is rejected
    When I request grouped event counts with the following query parameters:
      | group_by       | class_type |
      | sid             | site-247   |
      | camera_moved    | notabool    |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A non-numeric avg_speed max value is rejected
    When I request grouped event counts with the following query parameters:
      | group_by       | class_type |
      | sid             | site-247   |
      | avg_speed[max]  | abc         |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A valid group_timestamp_field is honored
    When I request grouped event counts with the following query parameters:
      | group_by              | class_type      |
      | sid                    | site-247         |
      | group_timestamp_field  | site_timestamp   |
    Then the response status should be 200
    And the response body's meta.grouping.group_timestamp_field should be "site_timestamp"

  Scenario: Pagination with per_page limits the returned entries
    When I request grouped event counts with the following query parameters:
      | group_by    | class_type |
      | sid          | site-247    |
      | page_number  | 1           |
      | per_page     | 2           |
    Then the response status should be 200
    And the response body's meta.pagination.per_page should be 2

  # Note: unlike the counts/speeds report endpoints, an unknown sid is not rejected here -
  # it is accepted and simply filters to zero matching records.
  Scenario: An unknown sid still succeeds and filters to zero records
    When I request grouped event counts with the following query parameters:
      | group_by | class_type |
      | sid       | site-000    |
    Then the response status should be 200

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request grouped event counts without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request grouped event counts without the X-FEClient-Key header
    Then the response status should be 401
