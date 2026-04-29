const express = require('express');
const http = require('http');
const { Server } = require('socket.io');
const cors = require('cors');
const https = require('https');
const { AssemblyAI } = require('assemblyai');
require('dotenv').config();

const app = express();
app.use(cors());
app.get('/health', (req, res) => res.send('OK'));

const assemblyClient = process.env.ASSEMBLYAI_API_KEY
    ? new AssemblyAI({ apiKey: process.env.ASSEMBLYAI_API_KEY })
    : null;

app.get('/assemblyai/check', async (req, res) => {
    if (!assemblyClient) {
        return res.status(500).json({
            ok: false,
            error: 'ASSEMBLYAI_API_KEY is not configured on the backend',
        });
    }

    try {
        await assemblyClient.streaming.createTemporaryToken({
            expires_in_seconds: 60,
        });
        res.json({
            ok: true,
            reachable: true,
            checkedAt: new Date().toISOString(),
        });
    } catch (error) {
        res.status(502).json({
            ok: false,
            reachable: false,
            error: error.message || String(error),
            checkedAt: new Date().toISOString(),
        });
    }
});

app.get('/assemblyai/token', async (req, res) => {
    if (!assemblyClient) {
        return res.status(500).json({
            error: 'ASSEMBLYAI_API_KEY is not configured on the backend',
        });
    }

    const requestedExpiry = Number(req.query.expires_in_seconds);
    const expiresInSeconds = Number.isFinite(requestedExpiry) && requestedExpiry > 0
        ? Math.min(Math.floor(requestedExpiry), 3600)
        : 300;

    try {
        const token = await assemblyClient.streaming.createTemporaryToken({
            expires_in_seconds: expiresInSeconds,
        });
        res.json({ token, expiresInSeconds });
    } catch (error) {
        res.status(502).json({
            error: error.message || String(error),
        });
    }
});

const server = http.createServer(app);
const io = new Server(server, {
    cors: {
        origin: "*",
        methods: ["GET", "POST"]
    }
});

// Map userId -> socketId
const userSockets = new Map();

io.on('connection', (socket) => {
    console.log(`New client connected: ${socket.id}`);

    socket.on('register', (userId) => {
        if (!userId) return;
        userSockets.set(userId, socket.id);
        socket.userId = userId;
        console.log(`User ${userId} registered`);
        socket.emit('registered', { success: true });
    });


    socket.on('private_message', (message) => {
        const { from, to, type, data, msgId, timestamp } = message;
        const targetSocketId = userSockets.get(to);
        
        if (targetSocketId) {
            io.to(targetSocketId).emit('private_message', {
                from,
                type,
                data,
                msgId: msgId || `srv_${Date.now()}`,
                timestamp: timestamp || Date.now()
            });
            console.log(`Message from ${from} to ${to} (${type})`);
        } else {
            socket.emit('error', { message: 'User not online' });
        }
    });

    socket.on('connection_request', (payload) => {
        const { from, to, timestamp } = payload || {};
        const targetSocketId = userSockets.get(to);

        if (targetSocketId) {
            io.to(targetSocketId).emit('connection_request', {
                from,
                timestamp: timestamp || Date.now()
            });
            console.log(`Connection request from ${from} to ${to}`);
        } else {
            socket.emit('error', { message: 'User not online' });
        }
    });

    socket.on('connection_accept', (payload) => {
        const { from, to, timestamp } = payload || {};
        const targetSocketId = userSockets.get(to);

        if (targetSocketId) {
            io.to(targetSocketId).emit('connection_accepted', {
                from,
                timestamp: timestamp || Date.now()
            });
            console.log(`Connection accepted by ${from} for ${to}`);
        }
    });

    socket.on('connection_decline', (payload) => {
        const { from, to, timestamp } = payload || {};
        const targetSocketId = userSockets.get(to);

        if (targetSocketId) {
            io.to(targetSocketId).emit('connection_declined', {
                from,
                timestamp: timestamp || Date.now()
            });
            console.log(`Connection declined by ${from} for ${to}`);
        }
    });

    socket.on('disconnect', () => {
        if (socket.userId) {
            userSockets.delete(socket.userId);
            console.log(`User ${socket.userId} disconnected`);
        }
    });
});

const PORT = process.env.PORT || 3000;
server.listen(PORT, () => {
    console.log(`WebSocket server running on port ${PORT}`);
});
