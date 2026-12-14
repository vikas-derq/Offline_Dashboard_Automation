@api
Feature: Events export status API
  As an API automation engineer
  I want to verify the export job status endpoint
  So that export job lookups are validated

  # Jobs are created with POST /api/v1/reports/events_export/async.
  Scenario: Starting an events export returns an accepted job
    When I start an async "events" export
    Then the response status should be 202
    And the "events" export job should be accepted

  Scenario: The status endpoint describes a started job
    When I start an async "events" export
    And I request the status of the started export
    Then the response status should be 200
    And the status should describe the started export job

  Scenario: An invalid filter is rejected when the job is requested
    When I start an async "events" export with the following query parameters:
      | sid               | site-247 |
      | severity_level[]  | X         |
    Then the response status should be 422
    And the response body should contain an error message

  # Fails intermittently because of the same backend bug as the aggregated counts export:
  # some jobs end "completed" with no file_url.
  @export-job-bug
  Scenario: A finished job produces an events CSV file limited by per_page
    When I start an async "events" export
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 5 rows

  Scenario: An unknown export id returns not found
    When I request the status of export "3fa85f64-5717-4562-b3fc-2c963f66afa6"
    Then the response status should be 404
    And the response body should contain an error message

  # Note: a malformed id is not rejected as a bad request - it is treated the same as an
  # unknown id and returns 404.
  Scenario: A malformed export id returns not found
    When I request the status of export "not-a-uuid"
    Then the response status should be 404
    And the response body should contain an error message

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request an export status without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request an export status without the X-FEClient-Key header
    Then the response status should be 401
