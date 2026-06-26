import json


def lambda_handler(event, context):
    print(f"Event received: {json.dumps(event)}")

    return {
        "message": "Hello from Lambda!",
        "stage": "production"
    }
