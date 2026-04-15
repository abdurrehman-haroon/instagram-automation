require "pgvector"
require "active_record/connection_adapters/postgresql_adapter"

module PgvectorActiveRecord
  class VectorType < ActiveModel::Type::Value
    def type
      :vector
    end

    def cast(value)
      decode(value)
    end

    def deserialize(value)
      decode(value)
    end

    def serialize(value)
      return value if value.is_a?(String) || value.nil?

      Pgvector.encode(value)
    end

    private

    def decode(value)
      return value if value.nil? || value.is_a?(Array)

      Pgvector.decode(value)
    end
  end

  module PostgreSQLClassMethods
    def initialize_type_map(map)
      super
      map.register_type "vector", VectorType.new
    end
  end
end

ActiveSupport.on_load(:active_record_postgresqladapter) do
  ActiveRecord::ConnectionAdapters::PostgreSQLAdapter.singleton_class.prepend(
    PgvectorActiveRecord::PostgreSQLClassMethods
  )

  ActiveRecord::ConnectionAdapters::PostgreSQLAdapter::NATIVE_DATABASE_TYPES[:vector] = {
    name: "vector"
  }
end
