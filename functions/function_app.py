import json

import azure.functions as func

from checks import handle

app = func.FunctionApp()


@app.service_bus_queue_trigger(arg_name="msg", queue_name="checks", connection="ServiceBusConnection")
@app.blob_output(arg_name="out", path="checks/{rand-guid}.json", connection="AzureWebJobsStorage")
def check(msg: func.ServiceBusMessage, out: func.Out[str]) -> None:
    out.set(json.dumps(handle(msg.get_body().decode())))
