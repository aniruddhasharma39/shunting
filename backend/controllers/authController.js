const db = require('../config/db');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const cloudinary = require('cloudinary').v2;

cloudinary.config({
  cloud_name: process.env.CLOUDINARY_CLOUD_NAME,
  api_key: process.env.CLOUDINARY_API_KEY,
  api_secret: process.env.CLOUDINARY_API_SECRET
});

async function uploadToCloudinary(fileBuffer, publicId) {
  return new Promise((resolve, reject) => {
    if (!process.env.CLOUDINARY_CLOUD_NAME) return resolve(null);
    const uploadStream = cloudinary.uploader.upload_stream(
      { public_id: publicId, resource_type: 'auto' },
      (error, result) => {
        if (error) return reject(error);
        resolve(result.secure_url);
      }
    );
    uploadStream.end(fileBuffer);
  });
}
const JWT_SECRET = process.env.JWT_SECRET || 'safeshunt_default_secret_key_change_me';

// Map designation strings to role codes
const designationToRole = {
  'Super Administrator': 'super_admin',
  'Zone Administrator': 'zone_admin',
  'Division Administrator': 'division_admin',
  'Yard Administrator': 'yard_admin',
  'Shunting Supervisor': 'supervisor',
  'Shunter': 'shunter',
};

// Helper for generating JWT token (now includes role)
const generateToken = (userId, employeeId, role) => {
  return jwt.sign(
    { id: userId, employeeId, role }, 
    JWT_SECRET, 
    { expiresIn: '30d' }
  );
};

const getAssignedYards = async (userId) => {
  const result = await db.query(
    `SELECT y.id, y.yard_name, y.station AS location, y.status
     FROM user_yard_assignments uya
     JOIN yards y ON uya.yard_id = y.id
     WHERE uya.user_id = $1 AND y.status = 'Active'`,
    [userId]
  );
  return result.rows;
};

const getAssignedZones = async (userId) => {
  const result = await db.query(
    `SELECT zone_name FROM user_zone_assignments WHERE user_id = $1`,
    [userId]
  );
  return result.rows.map(row => row.zone_name);
};

const getAssignedDivisions = async (userId) => {
  const result = await db.query(
    `SELECT division_name FROM user_division_assignments WHERE user_id = $1`,
    [userId]
  );
  return result.rows.map(row => row.division_name);
};

exports.register = async (req, res) => {
  const { fullName, employeeId, email, mobileNumber, designation, password, assignedYards, assignedZones, assignedDivisions } = req.body;

  try {
    // 1. Check if user already exists
    const userExists = await db.query('SELECT * FROM users WHERE employee_id = $1', [employeeId]);
    if (userExists.rows.length > 0) {
      return res.status(400).json({ message: 'User with this Employee ID already exists' });
    }

    // 2. Derive role from designation
    const role = designationToRole[designation] || 'shunter';

    // 2b. Strict Yard-First Validation: ensure a Yard exists for the assigned Zone / Division / Yard
    if (['yard_admin', 'supervisor', 'shunter'].includes(role)) {
      if (!Array.isArray(assignedYards) || assignedYards.length === 0) {
        return res.status(400).json({ message: 'A valid Yard must be selected. Please ask your administrator to create a yard first.' });
      }
      const yardCheck = await db.query('SELECT id FROM yards WHERE id = ANY($1)', [assignedYards]);
      if (yardCheck.rows.length === 0) {
        return res.status(400).json({ message: 'Selected Yard does not exist. Please create a yard first.' });
      }
    } else if (role === 'division_admin' && Array.isArray(assignedDivisions) && assignedDivisions.length > 0) {
      const divYardCheck = await db.query('SELECT id FROM yards WHERE division = ANY($1) LIMIT 1', [assignedDivisions]);
      if (divYardCheck.rows.length === 0) {
        return res.status(400).json({ message: 'No yard has been created in the selected Division yet.' });
      }
    } else if (role === 'zone_admin' && Array.isArray(assignedZones) && assignedZones.length > 0) {
      const zoneYardCheck = await db.query('SELECT id FROM yards WHERE zone = ANY($1) LIMIT 1', [assignedZones]);
      if (zoneYardCheck.rows.length === 0) {
        return res.status(400).json({ message: 'No yard has been created in the selected Zone yet.' });
      }
    }

    // Check if this is the first user in the system
    const userCountResult = await db.query('SELECT COUNT(*) FROM users');
    const isFirstUser = parseInt(userCountResult.rows[0].count) === 0;
    let isActive = isFirstUser; // Only the first user is active automatically

    if (req.body.isAdminCreatingUser) {
      const authHeader = req.headers.authorization;
      if (authHeader && authHeader.startsWith('Bearer ')) {
        const token = authHeader.split(' ')[1];
        try {
          const decoded = jwt.verify(token, JWT_SECRET);
          if (['super_admin', 'zone_admin', 'division_admin', 'yard_admin', 'supervisor'].includes(decoded.role)) {
            isActive = true;
          }
        } catch (err) {
          console.warn('Admin creation token verification failed', err);
        }
      }
    }

    // 3. Hash password
    const salt = await bcrypt.genSalt(10);
    const passwordHash = await bcrypt.hash(password, salt);

    // Start transaction for user creation and assignments
    await db.query('BEGIN');

    // 4. Insert user into DB
    const newUser = await db.query(
      'INSERT INTO users (full_name, employee_id, email, mobile_number, designation, password_hash, role, is_active) VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id, full_name, employee_id, email, mobile_number, designation, role',
      [fullName, employeeId, email, mobileNumber || null, designation, passwordHash, role, isActive]
    );

    const user = newUser.rows[0];

    // Assign Yards
    if (assignedYards && Array.isArray(assignedYards)) {
      for (const yardId of assignedYards) {
        await db.query('INSERT INTO user_yard_assignments (user_id, yard_id) VALUES ($1, $2) ON CONFLICT DO NOTHING', [user.id, yardId]);
      }
    }
    // Assign Zones
    if (assignedZones && Array.isArray(assignedZones)) {
      for (const zoneName of assignedZones) {
        await db.query('INSERT INTO user_zone_assignments (user_id, zone_name) VALUES ($1, $2) ON CONFLICT DO NOTHING', [user.id, zoneName]);
      }
    }
    // Assign Divisions
    if (assignedDivisions && Array.isArray(assignedDivisions)) {
      for (const divisionName of assignedDivisions) {
        await db.query('INSERT INTO user_division_assignments (user_id, division_name) VALUES ($1, $2) ON CONFLICT DO NOTHING', [user.id, divisionName]);
      }
      // Also link division admin to their parent zone (from request body)
      // This enables the hierarchy tree to correctly place them under their Zone Admin
      if (role === 'division_admin' && req.body.parentZone) {
        await db.query('INSERT INTO user_zone_assignments (user_id, zone_name) VALUES ($1, $2) ON CONFLICT DO NOTHING', [user.id, req.body.parentZone]);
      }
    }

    await db.query('COMMIT');

    const createdAssignedYards = await getAssignedYards(user.id);
    const createdAssignedZones = await getAssignedZones(user.id);
    const createdAssignedDivisions = await getAssignedDivisions(user.id);

    // 5. Return success and token (if active)
    res.status(201).json({
      message: isActive ? 'User registered successfully' : 'Registration successful! Please wait for admin approval.',
      user: {
        id: user.id,
        fullName: user.full_name,
        employeeId: user.employee_id,
        email: user.email,
        designation: user.designation,
        role: user.role,
        assignedYards: createdAssignedYards,
        assignedZones: createdAssignedZones,
        assignedDivisions: createdAssignedDivisions,
      },
      token: isActive ? generateToken(user.id, user.employee_id, user.role) : null
    });

  } catch (error) {
    await db.query('ROLLBACK');
    console.error('Error in register:', error);
    res.status(500).json({ message: 'Server error during registration' });
  }
};

exports.login = async (req, res) => {
  const { loginId, password } = req.body;

  try {
    // 1. Find user by employee ID or Email
    const userResult = await db.query('SELECT * FROM users WHERE employee_id = $1 OR email = $1', [loginId]);
    
    if (userResult.rows.length === 0) {
      return res.status(400).json({ message: 'Invalid credentials' });
    }

    const user = userResult.rows[0];

    // 2. Check if user is active
    if (user.is_active === false) {
      return res.status(403).json({ message: 'Account is pending approval or deactivated. Contact administrator.' });
    }

    // 3. Verify password
    const isMatch = await bcrypt.compare(password, user.password_hash);
    if (!isMatch) {
      return res.status(400).json({ message: 'Invalid credentials' });
    }

    // 4. Fetch assigned yards, zones, divisions
    const assignedYards = await getAssignedYards(user.id);
    const assignedZones = await getAssignedZones(user.id);
    const assignedDivisions = await getAssignedDivisions(user.id);

    // 5. Return user data and token
    res.status(200).json({
      message: 'Login successful',
      user: {
        id: user.id,
        fullName: user.full_name,
        employeeId: user.employee_id,
        email: user.email,
        designation: user.designation,
        role: user.role || 'shunter',
        profile_pic_url: user.profile_pic_url,
        assignedYards: assignedYards,
        assignedZones: assignedZones,
        assignedDivisions: assignedDivisions,
      },
      token: generateToken(user.id, user.employee_id, user.role || 'shunter')
    });

  } catch (error) {
    console.error('Error in login:', error);
    res.status(500).json({ message: 'Server error during login' });
  }
};

// GET /api/auth/me - Get current user profile with role and assigned yards
exports.getMe = async (req, res) => {
  try {
    const userResult = await db.query('SELECT * FROM users WHERE id = $1', [req.user.id]);
    if (userResult.rows.length === 0) {
      return res.status(404).json({ message: 'User not found' });
    }
    const user = userResult.rows[0];
    const assignedYards = await getAssignedYards(req.user.id);
    const assignedZones = await getAssignedZones(req.user.id);
    const assignedDivisions = await getAssignedDivisions(req.user.id);

    res.status(200).json({
      user: {
        id: user.id,
        fullName: user.full_name,
        employeeId: user.employee_id,
        email: user.email,
        designation: user.designation,
        role: user.role,
        profile_pic_url: user.profile_pic_url,
        assignedYards: assignedYards,
        assignedZones: assignedZones,
        assignedDivisions: assignedDivisions,
      },
    });
  } catch (error) {
    console.error('Error in getMe:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

exports.uploadProfilePicture = async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ message: 'No image file provided' });
    }
    const userId = req.user.id;
    
    // Upload to Cloudinary
    const publicId = `profile_pic_${userId}_${Date.now()}`;
    const cloudinaryUrl = await uploadToCloudinary(req.file.buffer, publicId);

    if (!cloudinaryUrl) {
      return res.status(500).json({ message: 'Failed to upload image to Cloudinary' });
    }

    await db.query('UPDATE users SET profile_pic_url = $1 WHERE id = $2', [cloudinaryUrl, userId]);

    res.json({ 
      message: 'Profile picture updated successfully', 
      profile_pic_url: cloudinaryUrl 
    });
  } catch (err) {
    console.error('Error uploading profile picture:', err);
    res.status(500).json({ message: 'Server error' });
  }
};

exports.deleteProfilePicture = async (req, res) => {
  try {
    const userId = req.user.id;
    await db.query('UPDATE users SET profile_pic_url = NULL WHERE id = $1', [userId]);

    res.json({ message: 'Profile picture deleted successfully' });
  } catch (err) {
    console.error('Error deleting profile picture:', err);
    res.status(500).json({ message: 'Server error' });
  }
};

// GET /api/auth/users - List all users
exports.listUsers = async (req, res) => {
  try {
    let whereClause = '';
    let params = [];

    if (req.user.role === 'yard_admin') {
      whereClause = ` WHERE u.role IN ('supervisor', 'shunter') OR u.id = $1`;
      params.push(req.user.id);
    } else if (req.user.role === 'supervisor') {
      whereClause = ` WHERE u.role = 'shunter' OR u.id = $1`;
      params.push(req.user.id);
    }

    // ─── Single batch query: fetch all users + their assignments in 4 total queries ───
    // This replaces the old N+1 pattern (3 queries × N users = up to 90+ DB round-trips).

    // 1. Fetch all users
    const usersResult = await db.query(
      `SELECT u.id, u.full_name, u.employee_id, u.email, u.designation,
              u.role, u.is_active, u.created_at, u.profile_pic_url
       FROM users u${whereClause} ORDER BY u.created_at ASC`,
      params
    );

    if (usersResult.rows.length === 0) {
      return res.status(200).json({ users: [] });
    }

    const userIds = usersResult.rows.map(u => u.id);

    // 2. Batch-fetch all yard assignments for these users in ONE query
    const yardsResult = await db.query(
      `SELECT uya.user_id, y.id AS yard_id, y.yard_name, y.station AS location, y.status
       FROM user_yard_assignments uya
       JOIN yards y ON uya.yard_id = y.id
       WHERE uya.user_id = ANY($1::uuid[]) AND y.status = 'Active'`,
      [userIds]
    );

    // 3. Batch-fetch all zone assignments for these users in ONE query
    const zonesResult = await db.query(
      `SELECT user_id, zone_name
       FROM user_zone_assignments
       WHERE user_id = ANY($1::uuid[])`,
      [userIds]
    );

    // 4. Batch-fetch all division assignments for these users in ONE query
    const divisionsResult = await db.query(
      `SELECT user_id, division_name
       FROM user_division_assignments
       WHERE user_id = ANY($1::uuid[])`,
      [userIds]
    );

    // Index the results by user_id for O(1) lookup
    const yardsByUser = {};
    for (const row of yardsResult.rows) {
      if (!yardsByUser[row.user_id]) yardsByUser[row.user_id] = [];
      yardsByUser[row.user_id].push({
        id: row.yard_id,
        yard_name: row.yard_name,
        location: row.location,
        status: row.status,
      });
    }

    const zonesByUser = {};
    for (const row of zonesResult.rows) {
      if (!zonesByUser[row.user_id]) zonesByUser[row.user_id] = [];
      zonesByUser[row.user_id].push(row.zone_name);
    }

    const divisionsByUser = {};
    for (const row of divisionsResult.rows) {
      if (!divisionsByUser[row.user_id]) divisionsByUser[row.user_id] = [];
      divisionsByUser[row.user_id].push(row.division_name);
    }

    // Assemble the final response using the in-memory index
    const users = usersResult.rows.map(user => ({
      id: user.id,
      fullName: user.full_name,
      employeeId: user.employee_id,
      email: user.email,
      designation: user.designation,
      role: user.role,
      isActive: user.is_active,
      createdAt: user.created_at,
      profile_pic_url: user.profile_pic_url,
      assignedYards: yardsByUser[user.id] || [],
      assignedZones: zonesByUser[user.id] || [],
      assignedDivisions: divisionsByUser[user.id] || [],
    }));

    res.status(200).json({ users });
  } catch (error) {
    console.error('Error in listUsers:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// GET /api/auth/zones - List all distinct zones
exports.listZones = async (req, res) => {
  try {
    const result = await db.query(`
      SELECT DISTINCT zone_name FROM user_zone_assignments
      INNER JOIN users ON users.id = user_zone_assignments.user_id
      WHERE users.role = 'zone_admin'
      ORDER BY zone_name
    `);
    res.json({ zones: result.rows.map(r => r.zone_name) });
  } catch (error) {
    console.error('Error in listZones:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// GET /api/auth/divisions - List all distinct divisions
exports.listDivisions = async (req, res) => {
  try {
    const result = await db.query(`
      SELECT DISTINCT division_name FROM user_division_assignments
      INNER JOIN users ON users.id = user_division_assignments.user_id
      WHERE users.role = 'division_admin'
      ORDER BY division_name
    `);
    res.json({ divisions: result.rows.map(r => r.division_name) });
  } catch (error) {
    console.error('Error in listDivisions:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// DELETE /api/auth/users/:id/zone/:zoneName - Remove zone assignment
exports.removeZoneAssignment = async (req, res) => {
  try {
    const { id, zoneName } = req.params;
    await db.query('DELETE FROM user_zone_assignments WHERE user_id = $1 AND zone_name = $2', [id, decodeURIComponent(zoneName)]);
    res.json({ message: 'Zone assignment removed.' });
  } catch (error) {
    console.error('Error in removeZoneAssignment:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// DELETE /api/auth/users/:id/division/:divisionName - Remove division assignment
exports.removeDivisionAssignment = async (req, res) => {
  try {
    const { id, divisionName } = req.params;
    await db.query('DELETE FROM user_division_assignments WHERE user_id = $1 AND division_name = $2', [id, decodeURIComponent(divisionName)]);
    res.json({ message: 'Division assignment removed.' });
  } catch (error) {
    console.error('Error in removeDivisionAssignment:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// PUT /api/auth/users/:id/toggle-active - Activate/deactivate user (Super Admin only)
exports.toggleUserActive = async (req, res) => {
  try {
    const { id } = req.params;

    // Prevent deactivating yourself
    if (id === req.user.id) {
      return res.status(400).json({ message: 'You cannot deactivate your own account.' });
    }

    // Immediate upper-level + Super Admin approval hierarchy
    const allowedTargetRoles = {
      super_admin: ['zone_admin', 'division_admin', 'yard_admin', 'supervisor', 'shunter'],
      zone_admin: ['division_admin'],
      division_admin: ['yard_admin'],
      yard_admin: ['supervisor', 'shunter'],
      supervisor: ['shunter'],
    };

    const targetUserCheck = await db.query('SELECT role, is_active FROM users WHERE id = $1', [id]);
    if (targetUserCheck.rows.length === 0) {
      return res.status(404).json({ message: 'User not found.' });
    }
    const targetRole = targetUserCheck.rows[0].role;
    const currentlyActive = targetUserCheck.rows[0].is_active;
    const allowed = allowedTargetRoles[req.user.role] || [];
    if (!allowed.includes(targetRole)) {
      return res.status(403).json({
        message: 'Forbidden: Only the immediate upper-level administrator or Super Admin can approve/manage this role.',
      });
    }

    // When approving/activating a user, verify their assigned Yard/Division/Zone has a created yard
    if (!currentlyActive) {
      if (['yard_admin', 'supervisor', 'shunter'].includes(targetRole)) {
        const uYards = await db.query(
          'SELECT y.id FROM user_yard_assignments uya JOIN yards y ON uya.yard_id = y.id WHERE uya.user_id = $1 LIMIT 1',
          [id]
        );
        if (uYards.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve user: No valid yard is assigned or created for this user.' });
        }
      } else if (targetRole === 'division_admin') {
        const uDivs = await db.query(
          'SELECT y.id FROM user_division_assignments uda JOIN yards y ON y.division = uda.division_name WHERE uda.user_id = $1 LIMIT 1',
          [id]
        );
        if (uDivs.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve Division Admin: No yard has been created in their division yet.' });
        }
      } else if (targetRole === 'zone_admin') {
        const uZones = await db.query(
          'SELECT y.id FROM user_zone_assignments uza JOIN yards y ON y.zone = uza.zone_name WHERE uza.user_id = $1 LIMIT 1',
          [id]
        );
        if (uZones.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve Zone Admin: No yard has been created in their zone yet.' });
        }
      }
    }

    const result = await db.query(
      'UPDATE users SET is_active = NOT is_active WHERE id = $1 RETURNING id, full_name, is_active',
      [id]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ message: 'User not found.' });
    }

    const user = result.rows[0];
    res.status(200).json({
      message: `User ${user.full_name} is now ${user.is_active ? 'active' : 'deactivated'}.`,
      isActive: user.is_active,
    });
  } catch (error) {
    console.error('Error in toggleUserActive:', error);
    res.status(500).json({ message: 'Server error' });
  }
};

// DELETE /api/auth/users/:id - Delete user completely (Super Admin only)
exports.deleteUser = async (req, res) => {
  try {
    const { id } = req.params;

    // Prevent deleting yourself
    if (id === req.user.id) {
      return res.status(400).json({ message: 'You cannot delete your own account.' });
    }

    // Immediate upper-level + Super Admin approval hierarchy
    const allowedTargetRoles = {
      super_admin: ['zone_admin', 'division_admin', 'yard_admin', 'supervisor', 'shunter'],
      zone_admin: ['division_admin'],
      division_admin: ['yard_admin'],
      yard_admin: ['supervisor', 'shunter'],
      supervisor: ['shunter'],
    };

    const targetUserCheck = await db.query('SELECT role, is_active FROM users WHERE id = $1', [id]);
    if (targetUserCheck.rows.length === 0) {
      return res.status(404).json({ message: 'User not found.' });
    }
    const targetRole = targetUserCheck.rows[0].role;
    const currentlyActive = targetUserCheck.rows[0].is_active;
    const allowed = allowedTargetRoles[req.user.role] || [];
    if (!allowed.includes(targetRole)) {
      return res.status(403).json({
        message: 'Forbidden: Only the immediate upper-level administrator or Super Admin can approve/manage this role.',
      });
    }

    // When approving/activating a user, verify their assigned Yard/Division/Zone has a created yard
    if (!currentlyActive) {
      if (['yard_admin', 'supervisor', 'shunter'].includes(targetRole)) {
        const uYards = await db.query(
          'SELECT y.id FROM user_yard_assignments uya JOIN yards y ON uya.yard_id = y.id WHERE uya.user_id = $1 LIMIT 1',
          [id]
        );
        if (uYards.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve user: No valid yard is assigned or created for this user.' });
        }
      } else if (targetRole === 'division_admin') {
        const uDivs = await db.query(
          'SELECT y.id FROM user_division_assignments uda JOIN yards y ON y.division = uda.division_name WHERE uda.user_id = $1 LIMIT 1',
          [id]
        );
        if (uDivs.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve Division Admin: No yard has been created in their division yet.' });
        }
      } else if (targetRole === 'zone_admin') {
        const uZones = await db.query(
          'SELECT y.id FROM user_zone_assignments uza JOIN yards y ON y.zone = uza.zone_name WHERE uza.user_id = $1 LIMIT 1',
          [id]
        );
        if (uZones.rows.length === 0) {
          return res.status(400).json({ message: 'Cannot approve Zone Admin: No yard has been created in their zone yet.' });
        }
      }
    }

    const result = await db.query(
      'DELETE FROM users WHERE id = $1 RETURNING id',
      [id]
    );

    if (result.rows.length === 0) {
      return res.status(404).json({ message: 'User not found.' });
    }

    res.status(200).json({ message: 'User deleted successfully.' });
  } catch (error) {
    console.error('Error in deleteUser:', error);
    if (error.code === '23503') { // Foreign key violation
      res.status(400).json({ message: 'Cannot delete user because they are associated with existing records (e.g., assignments or sessions).' });
    } else {
      res.status(500).json({ message: 'Server error' });
    }
  }
};
