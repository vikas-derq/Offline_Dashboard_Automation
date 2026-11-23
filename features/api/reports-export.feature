@api
Feature: Reports export API
  As an API automation engineer
  I want to verify the CSV export endpoint
  So that exported report data is validated

  Scenario: Exporting the events table returns a CSV with the events header
    When I request a report export with the following query parameters:
      | table      | events    |
      | sid         | site-247   |
      | per_page    | 5           |
    Then the response status should be 200
    And the response should be a CSV export with header "site_id,id,event_id,site_timestamp,day_of_the_week,speed (kph),time_in_red,location_lat,location_lng,event_type_label,direction,direction_label,severity_level,severity_level_label,pet,ttc,gap_time,max_speed (kph),approach,approach_label,movement,movement_label,detection_area,violator_class,near_miss_type_label,Road User A Class,Road User A Direction,Road User A Movement,Road User A Speed (kph),Road User B Class,Road User B Direction,Road User B Movement,Road User B Speed (kph)"

  Scenario: Exporting the event_counts table returns a CSV with the event_counts header
    When I request a report export with the following query parameters:
      | table      | event_counts |
      | sid         | site-247      |
      | per_page    | 5              |
    Then the response status should be 200
    And the response should be a CSV export with header "id,sid,camera_id,grid_id,class_type,zone_id,timestamp,waiting_time,avg_speed,camera_moved,created_at,updated_at"

  # Note: pg_base_events is an alias for events - same CSV header, not mentioned in the
  # endpoint's own "Invalid table parameter" error message, but it works.
  Scenario: Exporting the pg_base_events table returns the same header as events
    When I request a report export with the following query parameters:
      | table      | pg_base_events |
      | sid         | site-247        |
      | per_page    | 5                |
    Then the response status should be 200
    And the response should be a CSV export with header "site_id,id,event_id,site_timestamp,day_of_the_week,speed (kph),time_in_red,location_lat,location_lng,event_type_label,direction,direction_label,severity_level,severity_level_label,pet,ttc,gap_time,max_speed (kph),approach,approach_label,movement,movement_label,detection_area,violator_class,near_miss_type_label,Road User A Class,Road User A Direction,Road User A Movement,Road User A Speed (kph),Road User B Class,Road User B Direction,Road User B Movement,Road User B Speed (kph)"

  # Note: pg_base_counts is an alias for event_counts - same CSV header.
  Scenario: Exporting the pg_base_counts table returns the same header as event_counts
    When I request a report export with the following query parameters:
      | table      | pg_base_counts |
      | sid         | site-247        |
      | per_page    | 5                |
    Then the response status should be 200
    And the response should be a CSV export with header "id,sid,camera_id,grid_id,class_type,zone_id,timestamp,waiting_time,avg_speed,camera_moved,created_at,updated_at"

  Scenario: Missing table is rejected
    When I request a report export with the following query parameters:
      | sid | site-247 |
    Then the response status should be 400
    And the response body should contain an error message

  Scenario: An unrecognized table value is rejected
    When I request a report export with the following query parameters:
      | table | not_a_real_table |
      | sid    | site-247           |
    Then the response status should be 400
    And the response body should contain an error message

  # Note: the Swagger doc lists event_counts_grouped as a valid "table" value for this
  # endpoint, but it is actually rejected the same as an unrecognized table - a real
  # discrepancy between the documented and the implemented allowed values.
  Scenario: event_counts_grouped is documented as valid but is actually rejected
    When I request a report export with the following query parameters:
      | table      | event_counts_grouped |
      | sid         | site-247               |
      | group_by    | class_type             |
    Then the response status should be 400
    And the response body should contain an error message

  Scenario: Filtering by a valid severity_level succeeds
    When I request a report export with the following query parameters:
      | table              | events      |
      | sid                 | site-247     |
      | severity_level[]    | H             |
      | per_page            | 5              |
    Then the response status should be 200

  Scenario: An invalid severity_level value is rejected
    When I request a report export with the following query parameters:
      | table              | events      |
      | sid                 | site-247     |
      | severity_level[]    | X             |
    Then the response status should be 422
    And the response body should contain an error message

  Scenario: A non-numeric avg_speed max value is rejected
    When I request a report export with the following query parameters:
      | table           | event_counts |
      | sid              | site-247      |
      | avg_speed[max]   | abc            |
    Then the response status should be 422
    And the response body should contain an error message

  # Note: the Swagger doc says days_of_the_week[] "applies to table=events only" - passing
  # it with a different table is not rejected, it is simply ignored.
  Scenario: days_of_the_week is silently ignored on a table other than events
    When I request a report export with the following query parameters:
      | table                | event_counts |
      | sid                   | site-247      |
      | days_of_the_week[]    | MON            |
      | per_page              | 5               |
    Then the response status should be 200

  # Note: "health" is listed in this endpoint's own "Invalid table parameter" error message
  # as an allowed value, but it isn't actually implemented - it crashes with a 500
  # ("Unknown export type: health") rather than returning data or a clean 4xx. This is a
  # real backend bug worth reporting, not expected behavior to rely on.
  Scenario: table=health is accepted by validation but crashes with a server error
    When I request a report export with the following query parameters:
      | table | health    |
      | sid    | site-247   |
    Then the response status should be 500

  # Note: "health_counts" is also listed as an allowed value, but querying it leaks a raw
  # PostgreSQL syntax error in the response body as a 422 - another real backend bug.
  Scenario: table=health_counts is accepted by validation but returns a database error
    When I request a report export with the following query parameters:
      | table | health_counts |
      | sid    | site-247       |
    Then the response status should be 422

  Scenario: Missing X-Customer-API-Key header is rejected
    When I request a report export without the X-Customer-API-Key header
    Then the response status should be 401

  Scenario: Missing X-FEClient-Key header is rejected
    When I request a report export without the X-FEClient-Key header
    Then the response status should be 401
