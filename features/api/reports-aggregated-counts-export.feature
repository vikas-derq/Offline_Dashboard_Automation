@api
Feature: Async aggregated counts CSV export API
  As an API automation engineer
  I want to verify the async aggregated counts export endpoints
  So that export jobs, their status and the generated files are validated

  Scenario: Starting an export returns an accepted job
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 10           |
    Then the response status should be 202
    And the "aggregated counts" export job should be accepted

  Scenario: The status endpoint describes a started job
    When I start an async "aggregated counts" export
    And I request the status of the started export
    Then the response status should be 200
    And the status should describe the started export job

  Scenario: sid is optional
    When I start an async "aggregated counts" export with the following query parameters:
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 5            |
    Then the response status should be 202
    And the "aggregated counts" export job should be accepted

  Scenario: An explicit time_interval and timezone are accepted
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247          |
      | timestamp[start]  | {{START}}Z        |
      | timestamp[end]    | {{END}}Z          |
      | time_interval     | 60                |
      | timezone          | America/New_York  |
      | per_page          | 5                 |
    Then the response status should be 202
    And the "aggregated counts" export job should be accepted

  # Note: the Swagger doc doesn't mark the timestamps as required, but they are.
  Scenario: Missing timestamps are rejected
    When I start an async "aggregated counts" export with the following query parameters:
      | sid  | site-247 |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario Outline: An invalid <param> is rejected when the job is requested
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | <param>           | <value>      |
    Then the response status should be 422
    And the response body should contain an error message

    Examples:
      | param          | value      |
      | time_interval  | 7          |
      | timezone       | Not/AZone  |
      | class_type[]   | airplane   |

  Scenario: A timestamp that isn't ISO8601 is rejected
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | not-a-date   |
      | timestamp[end]    | {{END}}Z     |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: An unknown export id returns not found
    When I request the status of "aggregated counts" export "3fa85f64-5717-4562-b3fc-2c963f66afa6"
    Then the response status should be 404
    And the response body should contain an error message

  Scenario: Missing X-Customer-API-Key header is rejected
    When I start an async "aggregated counts" export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I start an async "aggregated counts" export without the X-FEClient-Key header
    Then the response status should be 401

  # The scenarios below assert the correct behavior of a finished job. They fail intermittently
  # because of a backend bug: many jobs end "failed" with "undefined method
  # 'attachment_reflections' for nil", or "completed" with no file_url. Exclude them with
  # --tags "not @export-job-bug" until it is fixed.
  @export-job-bug
  Scenario: A finished job produces a CSV file limited by per_page
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | per_page          | 10           |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 10 rows
    And every exported row should have "sid" equal to "site-247"
    And every exported time_interval should span 5 minutes

  @export-job-bug
  Scenario: The exported file honors class_type and time_interval
    When I start an async "aggregated counts" export with the following query parameters:
      | sid               | site-247     |
      | timestamp[start]  | {{START}}Z   |
      | timestamp[end]    | {{END}}Z     |
      | class_type[]      | vehicle      |
      | time_interval     | 60           |
      | per_page          | 20           |
    And I wait for the started export to finish
    Then the export should complete with a CSV file of at most 20 rows
    And every exported row should have "class" equal to "vehicle"
    And every exported time_interval should span 60 minutes
