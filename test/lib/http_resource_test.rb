require 'katello_test_helper'

module Katello
  class HttpResourceTest < ActiveSupport::TestCase
    class TestHttpResource < HttpResource
      self.site = 'http://localhost'
      def self.logger
        Rails.logger
      end
    end

    def setup
      @mock_response = stub(status: 200, body: '', headers: {})
      @mock_conn = stub
      TestHttpResource.stubs(:faraday_connection).returns(@mock_conn)
    end

    def test_query_string_empty_hash
      assert_equal '', TestHttpResource.query_string({})
    end

    def test_query_string_empty_array
      assert_equal '', TestHttpResource.query_string([])
    end

    def test_query_string_nil
      assert_equal '', TestHttpResource.query_string(nil)
    end

    def test_query_string_hash
      params = { foo: 'fru', bar: 'bru', arr: [:arr_one, :arr_two] }
      result = TestHttpResource.query_string(params)
      assert_equal "?foo=fru&bar=bru&arr=arr_one&arr=arr_two", result
    end

    def test_query_string_array_of_tuples
      params = [[:poolid, 'abc'], [:poolid, 'def'], [:include, 'id']]
      result = TestHttpResource.query_string(params)
      assert_equal "?poolid=abc&poolid=def&include=id", result
    end

    def test_hash_to_query_alias
      assert_equal "?foo=bar", TestHttpResource.hash_to_query(foo: 'bar')
    end

    def test_get
      @mock_conn.expects(:send).with(:get, '/path').yields(stub_request).returns(@mock_response)
      TestHttpResource.get('/path', headers: { 'headerOne' => 'headerOneValue' })
    end

    def test_get_no_headers
      @mock_conn.expects(:send).with(:get, '/path').yields(stub_request).returns(@mock_response)
      TestHttpResource.get('/path')
    end

    def test_get_with_params
      @mock_conn.expects(:send).with(:get, '/path?foo=bar').yields(stub_request).returns(@mock_response)
      TestHttpResource.get('/path', params: { foo: 'bar' })
    end

    def test_delete
      @mock_conn.expects(:send).with(:delete, '/path').yields(stub_request).returns(@mock_response)
      TestHttpResource.delete('/path', headers: { 'headerOne' => 'headerOneValue' })
    end

    def test_put
      @mock_conn.expects(:send).with(:put, '/path').yields(stub_request).returns(@mock_response)
      TestHttpResource.put('/path', { payloadKey: 'payloadValue' }, headers: { 'headerOne' => 'headerOneValue' })
    end

    def test_post
      @mock_conn.expects(:send).with(:post, '/path').yields(stub_request).returns(@mock_response)
      TestHttpResource.post('/path', { payloadKey: 'payloadValue' }, headers: { 'headerOne' => 'headerOneValue' })
    end

    def test_issue_request_with_custom_connection
      custom_conn = stub
      custom_conn.stubs(:url_prefix).returns(URI.parse('https://upstream.example.com'))
      custom_conn.expects(:send).with(:get, '/subscription/consumers').yields(stub_request).returns(@mock_response)
      TestHttpResource.issue_request(
        method: :get,
        path: '/subscription/consumers',
        headers: {},
        connection: custom_conn,
        process: false
      )
    end

    def test_issue_request_process_false_returns_raw_response
      @mock_conn.expects(:send).with(:get, '/path').yields(stub_request).returns(@mock_response)
      result = TestHttpResource.issue_request(method: :get, path: '/path', process: false)
      assert_equal @mock_response, result
    end

    def test_process_response_success
      response = stub(status: 200, body: '{"result": "ok"}')
      result = TestHttpResource.process_response(response)
      assert_equal response, result
    end

    def test_process_response_error
      response = stub(status: 404, body: '{"displayMessage": "Not found"}')
      error = assert_raises(HttpResource::HttpError) do
        TestHttpResource.process_response(response)
      end
      assert_equal '404', error.code
      assert_equal 'Not found', error.message
      assert_equal '{"displayMessage": "Not found"}', error.response_body
    end

    def test_process_response_plain_text_error_preserves_body
      response = stub(status: 500, body: 'upstream plain-text failure')
      error = assert_raises(HttpResource::HttpError) do
        TestHttpResource.process_response(response)
      end
      assert_equal '500', error.code
      assert_equal 'upstream plain-text failure', error.message
      assert_equal 'upstream plain-text failure', error.response_body
    end

    def test_raise_faraday_exception_without_http_response_raises_network_exception
      error = stub(message: 'execution expired', response: nil)

      network_error = assert_raises(HttpResource::NetworkException) do
        TestHttpResource.raise_faraday_exception(error, '/path', 'GET')
      end

      assert_match(/execution expired/, network_error.message)
      assert_match(%r{\(GET /path\)}, network_error.message)
    end

    private

    def stub_request
      req = stub
      req.stubs(:headers).returns({})
      req.stubs(:body=)
      req
    end

    # Regression: bodyless POST must send nil body + real headers, NOT the headers
    # hash smuggled into the payload slot. The old `.compact` produced
    # post({headers}) which serialized headers as an x-www-form-urlencoded body and
    # broke OAuth signing against Candlepin (Redmine #39637).
    def test_post_nil_payload_keeps_headers_as_headers
      headers = { headerOne: 'headerOneValue' }
      mock_response = stub(code: 200, body: '')
      # payload stays nil; headers stay in the headers slot
      RestClient::Resource.any_instance.expects(:post).with(nil, headers).returns(mock_response)
      TestHttpResource.post('/path', nil, headers)
    end

    # Regression: PUT with a nil body behaves the same as POST.
    def test_put_nil_payload_keeps_headers_as_headers
      headers = { headerOne: 'headerOneValue' }
      mock_response = stub(code: 200, body: '')
      RestClient::Resource.any_instance.expects(:put).with(nil, headers).returns(mock_response)
      TestHttpResource.put('/path', nil, headers)
    end

    # Regression: headerless GET must call get({}), never get(nil) (which raises
    # TypeError: no implicit conversion of nil into Hash) and never get(nil, nil)
    # (ArgumentError). This is the Candlepin ping path (get('/candlepin/status')).
    def test_get_no_headers_passes_empty_hash
      mock_response = stub(code: 200, body: '')
      RestClient::Resource.any_instance.expects(:get).with({}).returns(mock_response)
      TestHttpResource.get('/path')
    end

    # Regression: headerless DELETE must call delete({}), not delete(nil).
    def test_delete_no_headers_passes_empty_hash
      mock_response = stub(code: 200, body: '')
      RestClient::Resource.any_instance.expects(:delete).with({}).returns(mock_response)
      TestHttpResource.delete('/path')
    end

    def test_rest_client_passes_force_direct
      TestHttpResource.consumer_key = 'key'
      TestHttpResource.consumer_secret = 'secret'
      TestHttpResource.force_direct = true

      RestClient::Resource.expects(:new).with(anything, has_entry(:force_direct, true)).returns(stub)
      TestHttpResource.rest_client(Net::HTTP::Get, :get, '/path')
    ensure
      TestHttpResource.force_direct = nil
    end

    def test_rest_client_omits_force_direct_when_nil
      TestHttpResource.consumer_key = 'key'
      TestHttpResource.consumer_secret = 'secret'
      TestHttpResource.force_direct = nil

      RestClient::Resource.expects(:new).with(anything, Not(has_key(:force_direct))).returns(stub)
      TestHttpResource.rest_client(Net::HTTP::Get, :get, '/path')
    end
  end
end
