require "test_helper"

class ApiMoodEntriesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @payload = {
      entry_date: "2026-12-09",
      mood_level: 5,
      energy_level: 6,
      sleep_hours: 8,
      emotions: "Демо",
      note: "Вымышленная запись"
    }
  end

  test "requires a signed-in user and does not create an entry" do
    assert_no_difference "MoodEntry.count" do
      post "/api/v1/mood_entries", params: { mood_entry: @payload }, as: :json
    end

    assert_response :unauthorized
    assert_equal "authentication_required", response.parsed_body.fetch("error")
  end

  test "creates an entry only in the signed-in user's profile" do
    sign_in users(:one)

    assert_difference "profiles(:one).mood_entries.count", 1 do
      assert_no_difference "profiles(:two).mood_entries.count" do
        post "/api/v1/mood_entries",
             params: { mood_entry: @payload.merge(profile_id: profiles(:two).id) }, as: :json
      end
    end

    assert_response :created
    assert_equal "no-store", response.headers.fetch("Cache-Control")
    assert_equal %w[entry_date id], response.parsed_body.keys.sort
    assert_equal "2026-12-09", response.parsed_body.fetch("entry_date")
    assert_equal "Вымышленная запись",
                 profiles(:one).mood_entries.find(response.parsed_body.fetch("id")).note
  end

  test "rejects a second record for the same day" do
    sign_in users(:one)

    assert_no_difference "MoodEntry.count" do
      post "/api/v1/mood_entries",
           params: { mood_entry: @payload.merge(entry_date: mood_entries(:one).entry_date.iso8601) }, as: :json
    end

    assert_response :conflict
    assert_equal "duplicate_date", response.parsed_body.fetch("error")
  end

  test "rejects an impossible date and sleep hours outside the accepted range" do
    sign_in users(:one)

    assert_no_difference "MoodEntry.count" do
      post "/api/v1/mood_entries",
           params: { mood_entry: @payload.merge(entry_date: "2026-02-31", sleep_hours: 25) }, as: :json
    end

    assert_response 422
    assert_equal "validation_failed", response.parsed_body.fetch("error")
    assert_equal %w[entry_date sleep_hours], response.parsed_body.fetch("fields").sort
  end

  test "rejects an invalid payload structure" do
    sign_in users(:one)

    assert_no_difference "MoodEntry.count" do
      post "/api/v1/mood_entries", params: { mood_entry: "invalid" }, as: :json
    end

    assert_response :bad_request
    assert_equal "invalid_request", response.parsed_body.fetch("error")
  end

  test "does not accept form data in the JSON endpoint" do
    sign_in users(:one)

    assert_no_difference "MoodEntry.count" do
      post "/api/v1/mood_entries", params: { mood_entry: @payload }
    end

    assert_response :unsupported_media_type
    assert_equal "json_required", response.parsed_body.fetch("error")
  end
  test "history requires authentication" do
    get "/api/v1/mood_entries", as: :json
    assert_response :unauthorized
  end

  test "history returns only current user entries and no private profile identifiers" do
    sign_in users(:one)
    get "/api/v1/mood_entries", params: { profile_id: profiles(:two).id }, as: :json
    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    rows = response.parsed_body.fetch("entries")
    assert_equal profiles(:one).mood_entries.order(entry_date: :desc, id: :desc).pluck(:id), rows.map { |row| row.fetch("id") }
    assert rows.none? { |row| row.key?("profile_id") }
  end
end
