# The RESO client: reso_transport (which brings Faraday) and reso_cli's fixes to it. lib/reso_cli.rb
# autoloads this the first time a command uses ResoTransport or Faraday, so commands that never
# talk to the MLS don't load it.
require "reso_transport"
require_relative "transport_fixes"
