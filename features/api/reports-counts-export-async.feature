@api
Feature: Async counts CSV export API
  As an API automation engineer
  I want to verify the async counts export endpoints
  So that export jobs, their status and the generated files are validated

  # Jobs are started with POST /api/v1/reports/counts_export/async and checked with
  # GET /api/v1/reports/counts_export/{id}.

  Scenario: Starting an export returns an accepted job
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 10           |
    Then the response status should be 202
    And the "counts" export job should be accepted

  Scenario: The status endpoint describes a started job
    When I start an async "counts" export
    And I request the status of the started export
    Then the response status should be 200
    And the status should describe the started export job

  Scenario Outline: A job is accepted when filtering by <param>
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
      | per_page          | 5            |
    Then the response status should be 202
    And the "counts" export job should be accepted

    Examples:
      | param              | value                    |
      | id                 | ff74b428                 |
      | camera_id          | 2                        |
      | grid_id            | 1                        |
      | zone_id[]          | 135                      |
      | class_type[]       | bus                      |
      | waiting_time[min]  | 5                        |
      | waiting_time[max]  | 10                       |
      | avg_speed[min]     | 10                       |
      | avg_speed[max]     | 12                       |
      | camera_moved       | false                    |

  Scenario: sid and timestamps are optional
    When I start an async "counts" export with the following query parameters:
      | per_page | 5 |
    Then the response status should be 202
    And the "counts" export job should be accepted

  # Note: the doc says 422 for validation errors; they are raised when the job is requested,
  # so no job is created.
  Scenario Outline: An invalid <param> is rejected when the job is requested
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
      | per_page          | 5            |
    Then the response status should be 422
    And the response body should contain the error "<error>"

    Examples:
      | param              | value  | error                                                                    |
      | camera_moved       | maybe  | camera_moved contains invalid values: maybe. Allowed values: true, false |
      | waiting_time[min]  | abc    | waiting_time min value must be numeric                                   |
      | avg_speed[min]     | abc    | avg_speed min value must be numeric                                      |

  Scenario: An invalid class_type is rejected with the allowed values listed
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | class_type[]      | airplane     |
    Then the response status should be 422
    And the response body should contain the error "class_type contains invalid values: airplane. Allowed values: vehicle, pedestrian, bicycle, mobility_aid, person_mobility_device, bus, truck, single_unit_truck, car, motorbike, pickup_truck, minibus_van, articulated_truck, person, animal, tram"

  Scenario: A range with min above max is rejected
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | avg_speed[min]    | 12           |
      | avg_speed[max]    | 10           |
    Then the response status should be 422
    And the response body should contain the error "avg_speed min value cannot be greater than max value"

  # Note: the 422 body exposes the raw PostgreSQL error (PG::InvalidDatetimeFormat).
  Scenario: A timestamp that isn't a date is rejected
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | not-a-date   |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An unknown export id returns not found
    When I request the status of "counts" export "3fa85f64-5717-4562-b3fc-2c963f66afa6"
    Then the response status should be 404
    And the response body should contain the error "Export not found"

  Scenario: A malformed export id returns not found
    When I request the status of "counts" export "not-a-uuid"
    Then the response status should be 404
    And the response body should contain the error "Export not found"

  Scenario: Missing X-Customer-API-Key header is rejected
    When I start an async "counts" export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I start an async "counts" export without the X-FEClient-Key header
    Then the response status should be 401

  # The scenarios below assert the correct behavior of a finished job. They fail intermittently
  # because of the backend bug shared by all async exports: many jobs end "failed" with
  # "undefined method 'attachment_reflections' for nil", or "completed" with no file_url.
  # Exclude them with --tags "not @export-job-bug" until it is fixed.
  @export-job-bug
  Scenario: A finished job produces a CSV file limited by per_page
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 10           |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 10 rows
    And every exported row should have "sid" equal to "site-247"

  @export-job-bug
  Scenario: The exported file honors the class_type filter
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | class_type[]      | bus          |
      | per_page          | 7            |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 7 rows
    And every exported row should have "class_type" equal to "bus"

  # Today: 202, then the job fails with "PG::InvalidRowCountInLimitClause: ERROR: LIMIT must
  # not be negative". It should be rejected up front like the other validation errors.
  @counts-export-bug
  Scenario: A negative per_page is rejected when the job is requested
    When I start an async "counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | -1           |
    Then the response status should be 422
    And the response body should contain an error message
