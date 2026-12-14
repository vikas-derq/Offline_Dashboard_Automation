@api
Feature: Counts export status API
  As an API automation engineer
  I want to verify GET /api/v1/reports/counts_export/{id}
  So that counts export job lookups are validated

  # Jobs are started with POST /api/v1/reports/counts_export/async (see
  # reports-counts-export-async.feature).

  Scenario: The status body has exactly the documented fields
    When I start an async "counts" export
    And I request the status of the started export
    Then the response status should be 200
    And the export status should have exactly the fields id, status, file_url and error

  Scenario: A finished job reports a consistent final status
    When I start an async "counts" export
    And I wait for the started export to finish
    Then the response status should be 200
    And the export status should be finished and consistent
    And the export status should have exactly the fields id, status, file_url and error

  # file_url is a signed link regenerated on every request, so only its presence is compared.
  Scenario: A finished job's status doesn't change between requests
    When I start an async "counts" export
    And I wait for the started export to finish
    And I remember the export status
    And I request the status of the started export
    Then the response status should be 200
    And the response body should match the remembered export status

  Scenario: The job id is not case-sensitive
    When I start an async "counts" export
    And I request the status of the started export using an uppercase id
    Then the response status should be 200
    And the status should describe the started export job

  Scenario: An events export job is not found on the counts status endpoint
    When I start an async "events" export
    And I request the status of the started export from the "counts" export endpoint
    Then the response status should be 404
    And the response body should contain the error "Export not found"

  Scenario Outline: An unknown export id returns not found (<case>)
    When I request the status of "counts" export "<id>"
    Then the response status should be 404
    And the response body should contain the error "Export not found"

    Examples:
      | case               | id                                    |
      | unknown UUID       | 3fa85f64-5717-4562-b3fc-2c963f66afa6  |
      | nil UUID           | 00000000-0000-0000-0000-000000000000  |
      | malformed id       | not-a-uuid                            |
      | truncated UUID     | 3fa85f64-5717-4562                    |
      | SQL-like input     | ' OR 1=1--                            |

  Scenario: Missing X-Customer-API-Key header is rejected
    When I start an async "counts" export
    And I request the status of the started export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: An invalid X-Customer-API-Key header is rejected
    When I start an async "counts" export
    And I request the status of the started export with an invalid X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I start an async "counts" export
    And I request the status of the started export without the X-FEClient-Key header
    Then the response status should be 401

  # Bug: counts and aggregated counts jobs share one store, so each status endpoint also
  # returns the other's jobs (events jobs are correctly kept separate).
  @counts-export-bug
  Scenario: An aggregated counts export job is not found on the counts status endpoint
    When I start an async "aggregated counts" export
    And I request the status of the started export from the "counts" export endpoint
    Then the response status should be 404
    And the response body should contain the error "Export not found"

  # Fails intermittently: many jobs end "failed" with "undefined method 'attachment_reflections'
  # for nil", or "completed" with no file_url.
  @export-job-bug
  Scenario: A completed job's file_url downloads the counts CSV
    When I start an async "counts" export
    And I wait for the started export to finish
    Then the export should complete with a CSV file of 5 rows
    And every exported row should have "sid" equal to "site-247"
