export const EVENTS_CSV_HEADER = 'site_id,id,event_id,site_timestamp,day_of_the_week,speed (kph),time_in_red,location_lat,location_lng,event_type_label,direction,direction_label,severity_level,severity_level_label,pet,ttc,gap_time,max_speed (kph),approach,approach_label,movement,movement_label,detection_area,violator_class,near_miss_type_label,Road User A Class,Road User A Direction,Road User A Movement,Road User A Speed (kph),Road User B Class,Road User B Direction,Road User B Movement,Road User B Speed (kph)';

export const AGGREGATED_COUNTS_CSV_HEADER = 'sid,count,class,approach,lane,movement_type,movement,date,day_of_the_week,time_interval';
export const COUNTS_CSV_HEADER = 'id,sid,camera_id,grid_id,class_type,zone_id,timestamp,waiting_time,avg_speed,camera_moved,created_at,updated_at';

export function parseCsv(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const char = text[i];
    if (quoted) {
      if (char === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (char === '"') quoted = false;
      else field += char;
    } else if (char === '"') quoted = true;
    else if (char === ',') { row.push(field); field = ''; }
    else if (char === '\n') { row.push(field); rows.push(row); row = []; field = ''; }
    else if (char !== '\r') field += char;
  }
  if (field.length || row.length) { row.push(field); rows.push(row); }
  return rows;
}
