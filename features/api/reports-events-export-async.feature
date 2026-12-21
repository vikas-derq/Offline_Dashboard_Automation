@api
Feature: Async events CSV export API
  As an API automation engineer
  I want to verify POST /api/v1/reports/events_export/async
  So that events export jobs are accepted, validated and produce the right file

  # Job status lookups are covered in reports-events-export-Id.feature.
  # Array params take comma-separated values in the tables below; each value is sent as its
  # own query param.
  # Every job sets per_page: an unfiltered job exports up to 100,000 rows and holds up the
  # shared job queue for minutes.

  Scenario: Starting an export returns an accepted job
    When I start an async "events" export with the following query parameters:
      | sid       | site-247 |
      | per_page  | 10       |
    Then the response status should be 202
    And the "events" export job should be accepted

  Scenario: sid is optional
    When I start an async "events" export with the following query parameters:
      | per_page | 5 |
    Then the response status should be 202
    And the "events" export job should be accepted

  Scenario Outline: A job is accepted when filtering by <param>
    When I start an async "events" export with the following query parameters:
      | sid       | site-247  |
      | <param>   | <value>   |
      | per_page  | 5         |
    Then the response status should be 202
    And the "events" export job should be accepted

    Examples:
      | param               | value                                |
      | id                  | 2db54347                             |
      | event_id            | site-247_17052_33_1791289464047000   |
      | timestamp[start]    | {{START}}Z                           |
      | timestamp[end]      | {{END}}Z                             |
      | speed[min]          | 10                                   |
      | speed[max]          | 50                                   |
      | event_type[]        | 3                                    |
      | direction[]         | N,S,NE,I                             |
      | severity_level[]    | H,L                                  |
      | days_of_the_week[]  | 0                                    |
      | days_of_the_week[]  | SAT                                  |
      | days_of_the_week[]  | saturday                             |
      | days_of_the_week[]  | Monday,FRI,3                         |
      | hours_of_the_day[]  | 21,22,23,0                           |

  Scenario: A job is accepted with every filter combined
    When I start an async "events" export with the following query parameters:
      | sid                 | site-247      |
      | timestamp[start]    | {{START}}Z    |
      | timestamp[end]      | {{END}}Z      |
      | speed[min]          | 1             |
      | speed[max]          | 60            |
      | direction[]         | N,S,E,W       |
      | severity_level[]    | H,L           |
      | days_of_the_week[]  | 1,2,3,4,5     |
      | hours_of_the_day[]  | 7,8,9         |
      | per_page            | 5             |
    Then the response status should be 202
    And the "events" export job should be accepted

  Scenario Outline: An invalid <param> is rejected when the job is requested
    When I start an async "events" export with the following query parameters:
      | sid       | site-247  |
      | <param>   | <value>   |
      | per_page  | 5         |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | param               | value       | error                                                                                                     |
      | severity_level[]    | X           | severity_level accepts only: H, L, got: X                                                                 |
      | direction[]         | Q           | direction accepts only: N, S, E, W, NE, NW, SE, SW, I, got: Q                                             |
      | days_of_the_week[]  | 7           | days_of_the_week accepts only: 0-6 (0 = Sunday), SUN-SAT, or full weekday names (any casing), got: 7      |
      | days_of_the_week[]  | Funday      | days_of_the_week accepts only: 0-6 (0 = Sunday), SUN-SAT, or full weekday names (any casing), got: Funday |
      | hours_of_the_day[]  | 24          | hours_of_the_day accepts only: integers 0-23, got: 24                                                     |
      | hours_of_the_day[]  | -1          | hours_of_the_day accepts only: integers 0-23, got: -1                                                     |
      | hours_of_the_day[]  | abc         | hours_of_the_day accepts only: integers 0-23, got: abc                                                    |
      | speed[min]          | abc         | speed min value must be numeric                                                                           |
      | timestamp[start]    | not-a-date  | Invalid datetime format for timestamp start: not-a-date. Expected format: YYYY-MM-DDTHH:MM:SS+ZZ:ZZ       |

  Scenario: A valid value next to an invalid one is still rejected
    When I start an async "events" export with the following query parameters:
      | sid                 | site-247  |
      | hours_of_the_day[]  | 3,24      |
      | per_page            | 5         |
    Then the response status should be 422
    And the response body should contain the error "hours_of_the_day accepts only: integers 0-23, got: 24"

  Scenario: A speed range with min above max is rejected
    When I start an async "events" export with the following query parameters:
      | sid         | site-247  |
      | speed[min]  | 10        |
      | speed[max]  | 5         |
      | per_page    | 5         |
    Then the response status should be 422
    And the response body should contain the error "speed min value cannot be greater than max value"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I start an async "events" export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I start an async "events" export without the X-FEClient-Key header
    Then the response status should be 401

  # The scenarios below check the finished file. They fail intermittently because of the backend
  # bug shared by all async exports: many jobs end "failed" with "undefined method
  # 'attachment_reflections' for nil", or "completed" with no file_url.
  @export-job-bug
  Scenario: The exported file honors days_of_the_week
    When I start an async "events" export with the following query parameters:
      | sid                 | site-247  |
      | days_of_the_week[]  | SAT       |
      | per_page            | 5         |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 5 rows
    And every exported row should have "day_of_the_week" equal to "Saturday"
    And every exported row should have "event_id" starting with "site-247_"

  @export-job-bug
  Scenario: The exported file honors event_type
    When I start an async "events" export with the following query parameters:
      | sid           | site-247  |
      | event_type[]  | 3         |
      | per_page      | 5         |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 5 rows
    And every exported row should have "event_type_label" equal to "Wrong Way Driver"

  # Bug: an unknown event_type is not validated like the other filters; it is ignored and the
  # job exports unfiltered events.
  @events-export-bug
  Scenario: An unknown event_type is rejected when the job is requested
    When I start an async "events" export with the following query parameters:
      | sid           | site-247  |
      | event_type[]  | bogus     |
      | per_page      | 5         |
    Then the response status should be 422
    And the response body should contain an error message

  # Bug: an invalid per_page is accepted with 202 instead of being validated up front.
  @events-export-bug
  Scenario Outline: An invalid per_page (<value>) is rejected when the job is requested
    When I start an async "events" export with the following query parameters:
      | sid       | site-247  |
      | per_page  | <value>   |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | value |
      | -1    |
      | abc   |
