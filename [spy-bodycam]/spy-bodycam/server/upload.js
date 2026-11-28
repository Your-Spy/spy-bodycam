const https = require('https');

const services = {
    discord: {
        field: 'file',
        request: (webhook) => {
            const url = new URL(webhook);
            url.searchParams.set('wait', 'true');
            return { url, headers: {} };
        },
        readUrl: (body) => body.attachments?.[0]?.url,
    },
    fivemanage: {
        field: 'video',
        request: (token) => ({ url: new URL('https://api.fivemanage.com/api/video'), headers: { Authorization: token } }),
        readUrl: (body) => body.url,
    },
    fivemerr: {
        field: 'file',
        request: (token) => ({ url: new URL('https://api.fivemerr.com/v1/media/videos'), headers: { Authorization: token } }),
        readUrl: (body) => body.url,
    },
};

function postVideo(url, headers, field, video) {
    const boundary = `spybodycam${Date.now()}`;
    const body = Buffer.concat([
        Buffer.from(`--${boundary}\r\nContent-Disposition: form-data; name="${field}"; filename="video.webm"\r\nContent-Type: video/webm\r\n\r\n`),
        video,
        Buffer.from(`\r\n--${boundary}--\r\n`),
    ]);

    return new Promise((resolve, reject) => {
        const req = https.request(url, {
            method: 'POST',
            headers: {
                ...headers,
                'Content-Type': `multipart/form-data; boundary=${boundary}`,
                'Content-Length': body.length,
            },
        }, (res) => {
            const chunks = [];
            res.on('data', (chunk) => chunks.push(chunk));
            res.on('end', () => {
                const text = Buffer.concat(chunks).toString();
                if (res.statusCode < 200 || res.statusCode >= 300) {
                    return reject(new Error(`HTTP ${res.statusCode} ${text}`));
                }
                try {
                    resolve(JSON.parse(text));
                } catch {
                    reject(new Error(`unexpected response: ${text}`));
                }
            });
        });
        req.on('error', reject);
        req.end(body);
    });
}

exports('uploadVideo', async (service, target, videoData, done) => {
    const config = services[service];
    if (!config) return done(false, `unknown upload service "${service}"`);

    try {
        const { url, headers } = config.request(target);
        const response = await postVideo(url, headers, config.field, Buffer.from(videoData, 'base64'));
        const videoUrl = config.readUrl(response);
        if (!videoUrl) throw new Error('response has no video url');
        done(videoUrl);
    } catch (err) {
        done(false, err.message);
    }
});
