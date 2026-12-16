-- Historic rides have no road selection.
ALTER TABLE rides ADD COLUMN route_id varchar(64);
ALTER TABLE rides ADD COLUMN vehicle_type varchar(16)
  CHECK (vehicle_type IN ('MOTORBIKE','CAR_4','CAR_7'));
