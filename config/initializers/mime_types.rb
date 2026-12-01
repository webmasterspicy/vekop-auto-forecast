Mime::Type.register "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", :xlsx
Mime::Type.register "application/x-yaml", :yaml unless Mime::Type.lookup_by_extension(:yaml)
