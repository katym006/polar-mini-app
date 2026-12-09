module Api
  module V1
    class MoodEntriesController < ApplicationController
      prepend_before_action :require_signed_in_user

      rescue_from ActionController::InvalidAuthenticityToken, with: :invalid_csrf_token
      rescue_from ActionController::BadRequest, ActionController::ParameterMissing,
                  with: :invalid_request
      rescue_from CanCan::AccessDenied, with: :access_denied

      def index
        entries = current_user.profile&.mood_entries
        page = [ params[:page].to_i, 1 ].max
        rows = entries ? entries.order(entry_date: :desc, id: :desc).offset((page - 1) * 20).limit(21).to_a : []
        render json: {
          entries: rows.first(20).map { |entry| entry.as_json(only: %i[id entry_date mood_level energy_level anxiety_level sleep_hours note]) },
          next_page: rows.size > 20 ? page + 1 : nil
        }
      end

      def create
        return render_error("json_required", :unsupported_media_type) unless request.media_type == "application/json"

        attributes = mood_entry_params
        profile = current_user.profile || current_user.create_profile!(display_name: current_user.name.presence || "Пользователь Polar")
        entry = profile.mood_entries.new(attributes)
        authorize! :create, entry

        if entry.save
          render json: { id: entry.id, entry_date: entry.entry_date.iso8601 }, status: :created
        elsif entry.errors.of_kind?(:entry_date, :taken)
          duplicate_date
        else
          render json: { error: "validation_failed", fields: entry.errors.attribute_names }, status: :unprocessable_entity
        end
      rescue ActiveRecord::RecordNotUnique
        raise unless profile&.mood_entries&.exists?(entry_date: attributes[:entry_date])

        duplicate_date
      end

      private

      def mood_entry_params
        attributes = params.expect(mood_entry: %i[entry_date mood_level energy_level sleep_hours emotions note])
        attributes[:entry_date] = parse_date(attributes[:entry_date])
        attributes
      end

      def parse_date(value)
        return unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

        Date.iso8601(value)
      rescue Date::Error
        nil
      end

      def require_signed_in_user
        prevent_caching
        render_error("authentication_required", :unauthorized) unless user_signed_in?
      end

      def prevent_caching
        response.headers["Cache-Control"] = "no-store"
      end

      def invalid_request
        render_error("invalid_request", :bad_request)
      end

      def invalid_csrf_token
        render_error("invalid_csrf_token", :forbidden)
      end

      def access_denied
        render_error("access_denied", :forbidden)
      end

      def duplicate_date
        render json: { error: "duplicate_date", fields: [ "entry_date" ] }, status: :conflict
      end

      def render_error(code, status)
        render json: { error: code }, status: status
      end
    end
  end
end
