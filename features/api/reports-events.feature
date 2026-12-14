@api
Feature: Events report API
  As an API automation engineer
  I want to verify the events report endpoint
  So that raw event listings and their filters are validated

  Scenario: Valid request returns event records for the site
    When I request the events report with the following query parameters:
      | sid          | site-247 |
      | page_number  | 1         |
      | per_page     | 20        |
    Then the response status should be 200
    And the response body should contain event records
    And every event record should have "sid" equal to "site-247"
    And the response body's meta.pagination.page_number should be 1
    And the response body's meta.pagination.per_page should be 20

  Scenario: A request with no filters still succeeds
    When I request the events report with the following query parameters:
      | per_page | 5 |
    Then the response status should be 200
    And the response body should contain event records

  Scenario: An unknown sid returns no records instead of an error
    When I request the events report with the following query parameters:
      | sid | site-000 |
    Then the response status should be 200
    And the response body should contain no event records

  Scenario: Requesting a later page honors page_number
    When I request the events report with the following query parameters:
      | sid          | site-247 |
      | page_number  | 2         |
      | per_page     | 2         |
    Then the response status should be 200
    And the response body's meta.pagination.page_number should be 2
    And the response body's meta.pagination.per_page should be 2

  Scenario: Filtering by severity_level returns only matching records
    When I request the events report with the following query parameters:
      | sid               | site-247 |
      | severity_level[]  | H         |
      | per_page          | 50        |
    Then the response status should be 200
    And every event record should have "severity_level" equal to "H"

  Scenario: Filtering by direction returns only matching records
    When I request the events report with the following query parameters:
      | sid          | site-247 |
      | direction[]  | N         |
      | per_page     | 50        |
    Then the response status should be 200
    And every event record should have "direction" equal to "N"

  Scenario: Filtering by detection_area returns only matching records
    When I request the events report with the following query parameters:
      | sid               | site-247 |
      | detection_area[]  | N         |
      | per_page          | 50        |
    Then the response status should be 200
    And every event record should have "detection_area" equal to "N"

  Scenario: Filtering by event_type returns only matching records
    When I request the events report with the following query parameters:
      | sid           | site-247 |
      | event_type[]  | 3         |
      | per_page      | 50        |
    Then the response status should be 200
    And every event record should have "event_type" equal to "3"

  Scenario: Filtering by a speed range returns only records within it
    When I request the events report with the following query parameters:
      | sid         | site-247 |
      | speed[min]  | 10        |
      | speed[max]  | 50        |
      | per_page    | 50        |
    Then the response status should be 200
    And every event record should have "speed" between 10 and 50

  Scenario: Filtering by day of the week returns only matching records
    When I request the events report with the following query parameters:
      | sid                 | site-247 |
      | days_of_the_week[]  | MON       |
      | per_page            | 50        |
    Then the response status should be 200
    And every event record should have "day_of_the_week" equal to "Monday"

  Scenario: Filtering by a timestamp range returns only records within it
    When I request the events report with the following query parameters:
      | sid               | site-247              |
      | timestamp[start]  | {{START}}Z  |
      | timestamp[end]    | {{END}}Z  |
      | per_page          | 50                     |
    Then the response status should be 200
    And every event record should have a timestamp between "{{START}}Z" and "{{END}}Z"

  Scenario: Filtering by hour of the day succeeds
    When I request the events report with the following query parameters:
      | sid                 | site-247 |
      | hours_of_the_day[]  | 21        |
      | per_page            | 5         |
    Then the response status should be 200
    And the response body should contain event records

  Scenario: Filtering by approach and movement is accepted
    When I request the events report with the following query parameters:
      | sid          | site-247 |
      | approach[]   | N         |
      | movement[]   | LT        |
    Then the response status should be 200

  Scenario: Filtering by road user class with applies_to succeeds
    When I request the events report with the following query parameters:
      | sid                            | site-247 |
      | road_user_class[selected][]    | car       |
      | road_user_class[applies_to]    | any       |
      | per_page                       | 5         |
    Then the response status should be 200
    And the response body should contain event records

  # The Swagger doc says the legacy applies_to values "either"/"both" are still accepted.
  Scenario: A legacy applies_to value is still accepted
    When I request the events report with the following query parameters:
      | sid                            | site-247 |
      | road_user_class[selected][]    | car       |
      | road_user_class[applies_to]    | either    |
      | per_page                       | 5         |
    Then the response status should be 200

  Scenario: Filtering by road user movement with applies_to succeeds
    When I request the events report with the following query parameters:
      | sid                               | site-247 |
      | road_user_movement[selected][]    | LT        |
      | road_user_movement[applies_to]    | any       |
      | per_page                          | 5         |
    Then the response status should be 200

  # Note: the Swagger doc doesn't say so, but a road_user_* filter must include both
  # "selected" and "applies_to" - sending only "selected" is rejected.
  Scenario: A road user filter without applies_to is rejected
    When I request the events report with the following query parameters:
      | sid                             | site-247 |
      | road_user_direction[selected][] | N         |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid applies_to value is rejected
    When I request the events report with the following query parameters:
      | sid                            | site-247 |
      | road_user_class[selected][]    | car       |
      | road_user_class[applies_to]    | bogus     |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid road user direction value is rejected
    When I request the events report with the following query parameters:
      | sid                                | site-247 |
      | road_user_direction[selected][]    | Z         |
      | road_user_direction[applies_to]    | any       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An invalid road user movement value is rejected
    When I request the events report with the following query parameters:
      | sid                               | site-247 |
      | road_user_movement[selected][]    | XX        |
      | road_user_movement[applies_to]    | any       |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario Outline: An invalid <param> value is rejected
    When I request the events report with the following query parameters:
      | sid      | site-247 |
      | <param>  | <value>  |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | param               | value |
      | severity_level[]    | X     |
      | direction[]         | Z     |
      | approach[]          | Z     |
      | movement[]          | XX    |
      | detection_area[]    | Z     |
      | days_of_the_week[]  | FOO   |
      | hours_of_the_day[]  | 24    |

  Scenario Outline: A non-numeric <param> value is rejected
    When I request the events report with the following query parameters:
      | sid      | site-247 |
      | <param>  | abc      |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | param            |
      | speed[min]       |
      | speed[max]       |
      | time_in_red[min] |
      | pet[max]         |
      | ttc[min]         |
      | gap_time[max]    |
      | max_speed[min]   |

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request the events report without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request the events report without the X-FEClient-Key header
    Then the response status should be 401
