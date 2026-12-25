import unittest
from unittest.mock import patch

from app import REQUEST_COUNT, app


def request_count():
    return REQUEST_COUNT._value.get()


class AppTest(unittest.TestCase):

    def setUp(self):
        self.client = app.test_client()

    def test_home_page_answers(self):
        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.text, 'Observability Platform Running')

    def test_health_reports_up(self):
        response = self.client.get('/health')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json, {'status': 'UP'})

    def test_unknown_page_is_not_found(self):
        self.assertEqual(self.client.get('/missing').status_code, 404)

    def test_visits_are_counted(self):
        before = request_count()
        self.client.get('/')
        self.client.get('/health')
        self.assertEqual(request_count(), before + 2)

    def test_prometheus_scrapes_are_not_counted(self):
        before = request_count()
        self.client.get('/metrics')
        self.assertEqual(request_count(), before)

    def test_metrics_expose_the_counter_used_by_the_dashboard(self):
        self.client.get('/')
        response = self.client.get('/metrics')
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.content_type.startswith('text/plain'))
        self.assertIn(f'http_requests_total {request_count()}', response.text)

    def test_visits_are_logged(self):
        with patch('app.logging.info') as log:
            self.client.get('/')
            self.client.get('/health')
        self.assertEqual(
            [call.args[0] for call in log.call_args_list],
            ['Home page visited', 'Health endpoint called'])


if __name__ == '__main__':
    unittest.main()
