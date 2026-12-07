module ResoCli
  # Fixes for how reso_transport reads values, until they're made there.
  module TransportFixes
    # A field whose metadata type is a collection (or a flags enum) is read as a JSON array or,
    # failing that, a comma-separated string. Some feeds send something else for such a field:
    # Connect Data Labs types RawMlsProperty's RawMlsFields as
    # Collection(System.Collections.Generic.KeyValuePair_2OfString_String) but sends one JSON
    # object of the MLS's own field names and values, which reso_transport tried to split as a
    # string. A value that's neither an array nor a string is kept as it was sent (an object is
    # still parsed by its complex type, so dates in it become dates as usual).
    module CollectionValues
      def parse(value)
        return super if !multi || value.is_a?(Array) || value.is_a?(String)

        type = parser_object
        value.is_a?(Hash) && type.is_a?(ResoTransport::EntityType) ? type.parse_value(value) : value
      end
    end

    ResoTransport::Property.prepend(CollectionValues)
  end
end
