# frozen_string_literal: true
require "test_helper"
require 'helpers/tagable_model_tests'

module Electrical
  class MotorTest < ActiveSupport::TestCase
    include TagableModelTests

    def setup
      setup_common_test_data
      @resource.electrical_demand = create(:electrical_demand, demandable: @resource)
    end

    test_required_fields(:motor_type)
    test_ransackable_search(:notes)
    test_ransackable_association_search(:tag, :notes)
    test_enum_field(:motor_type)
    test_enum_field(:frame_size)
    test_demandable_association
    test_ingress_protection_format
    test_ip_rating_display

    # Exportable (see app/models/concerns/exportable.rb)
    test_export_scope
    test_export_row(:motor_type, :frame_size, :poles, :ingress_protection, :speed_rated, :notes)
  end
end