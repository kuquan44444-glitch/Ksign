import {AwsClient} from "./aws4fetch.mjs";
import {makeB2Worker} from "./b2-direct.mjs";
export default makeB2Worker({
  sign: async (config,url,options) => {
    const client=new AwsClient({accessKeyId:config.B2_KEY_ID,secretAccessKey:config.B2_APPLICATION_KEY,service:"s3",region:config.B2_REGION,retries:0});
    return (await client.sign(url, options)).url;
  },
});
