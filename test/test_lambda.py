import sys
sys.path.insert(0, "lambda")

from main import lambda_handler


def test_lambda_handler():
    result = lambda_handler({}, None)
    assert result["message"] == "Bienvenido a Lambda"
    assert result["stage"] == "production"
