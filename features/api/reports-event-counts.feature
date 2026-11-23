@api
Feature: Event counts report API
  As an API automation engineer
  I want to verify the event counts endpoint
  So that raw event-count record listings are validated

  Scenario: A request with no filters still succeeds and returns records
    When I request event counts with the following query parameters:
      | page_number | 1 |
    Then the response status should be 200
    And the response body should contain event count records

  Scenario: Filtering by sid succeeds
    When I request event counts with the following query parameters:
      | sid | site-247 |
    Then the response status should be 200
    And the response body should contain event count records

  Scenario: An unknown sid still succeeds and returns no records
    When I request event counts with the following query parameters:
      | sid | site-000 |
    Then the response status should be 200
    And the response body should contain no event count records

  Scenario: Filtering by a valid class_type succeeds
    When I request event counts with the following query parameters:
      | sid           | site-247 |
      | class_type[]   | vehicle   |
    Then the response status should be 200
    And the response body should contain event count records

  # Note: the Swagger doc says class_type[] accepts "max 3 values: vehicle, pedestrian,
  # bicycle", but the real allowed list is much larger and a 4th value is not rejected.
  Scenario: More than the documented maximum of 3 class_type values is still accepted
    When I request event counts with 4 class_type filters
    Then the response status should be 200

  Scenario: An invalid class_type value is rejected
    When I request event counts with the following query parameters:
      | sid           | site-247 |
      | class_type[]   | airplane  |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a valid waiting_time range succeeds
    When I request event counts with the following query parameters:
      | sid                | site-247 |
      | waiting_time[min]   | 1         |
      | waiting_time[max]   | 100       |
    Then the response status should be 200

  Scenario: A non-numeric waiting_time min value is rejected
    When I request event counts with the following query parameters:
      | sid                | site-247 |
      | waiting_time[min]   | abc       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A non-numeric waiting_time max value is rejected
    When I request event counts with the following query parameters:
      | sid                | site-247 |
      | waiting_time[max]   | abc       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A non-numeric avg_speed min value is rejected
    When I request event counts with the following query parameters:
      | sid            | site-247 |
      | avg_speed[min]  | abc       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A non-numeric avg_speed max value is rejected
    When I request event counts with the following query parameters:
      | sid            | site-247 |
      | avg_speed[max]  | abc       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by camera_moved=false succeeds
    When I request event counts with the following query parameters:
      | sid            | site-247 |
      | camera_moved    | false     |
    Then the response status should be 200
    And the response body should contain event count records

  Scenario: An invalid camera_moved value is rejected
    When I request event counts with the following query parameters:
      | sid            | site-247 |
      | camera_moved    | notabool  |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: Filtering by a zone_id succeeds
    When I request event counts with the following query parameters:
      | sid        | site-247 |
      | zone_id[]   | 27        |
    Then the response status should be 200

  Scenario: Filtering by a timestamp range succeeds
    When I request event counts with the following query parameters:
      | sid                | site-247              |
      | timestamp[start]    | 2026-08-22T00:00:00   |
      | timestamp[end]      | 2026-09-27T23:59:59   |
    Then the response status should be 200

  Scenario: Pagination with per_page limits the returned records
    When I request event counts with the following query parameters:
      | sid           | site-247 |
      | page_number    | 1         |
      | per_page       | 2         |
    Then the response status should be 200
    And the response body's meta.pagination.per_page should be 2

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request event counts without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request event counts without the X-FEClient-Key header
    Then the response status should be 401
