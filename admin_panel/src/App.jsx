
import { useEffect, useState } from 'react';
import {
  collection,
  onSnapshot,
  doc,
  updateDoc,
} from 'firebase/firestore';

import { db } from './firebase';
import './App.css';

function App() {
  const [orders, setOrders] = useState([]);
  const [dealers, setDealers] = useState([]);
  const [serviceRequests, setServiceRequests] = useState([]);

  const [loading, setLoading] = useState(true);
  const [dealerLoading, setDealerLoading] = useState(true);
  const [serviceLoading, setServiceLoading] = useState(true);

  const [error, setError] = useState('');
  const [dealerError, setDealerError] = useState('');
  const [serviceError, setServiceError] = useState('');

  const [updatingOrderId, setUpdatingOrderId] = useState('');
  const [updatingDealerId, setUpdatingDealerId] = useState('');
  const [updatingServiceId, setUpdatingServiceId] = useState('');

  // Listen to customer orders.
  useEffect(() => {
    const unsubscribe = onSnapshot(
      collection(db, 'orders'),
      (snapshot) => {
        setOrders(snapshot.docs.map((document) => ({
          id: document.id,
          ...document.data(),
        })));
        setLoading(false);
        setError('');
      },
      (err) => {
        setError(err.message);
        setLoading(false);
      }
    );

    return () => unsubscribe();
  }, []);

  // Listen to dealer applications.
  useEffect(() => {
    const unsubscribe = onSnapshot(
      collection(db, 'dealers'),
      (snapshot) => {
        setDealers(snapshot.docs.map((document) => ({
          id: document.id,
          ...document.data(),
        })));
        setDealerLoading(false);
        setDealerError('');
      },
      (err) => {
        console.error('Dealer loading error:', err);
        setDealerError(err.message);
        setDealerLoading(false);
      }
    );

    return () => unsubscribe();
  }, []);

  // Listen to customer service requests.
  useEffect(() => {
    const unsubscribe = onSnapshot(
      collection(db, 'serviceRequests'),
      (snapshot) => {
        setServiceRequests(snapshot.docs.map((document) => ({
          id: document.id,
          ...document.data(),
        })));

        setServiceLoading(false);
        setServiceError('');
      },
      (err) => {
        console.error('Service request loading error:', err);
        setServiceError(err.message);
        setServiceLoading(false);
      }
    );

    return () => unsubscribe();
  }, []);

  // Update customer order status.
  const handleStatusChange = async (orderId, newStatus) => {
    try {
      setUpdatingOrderId(orderId);

      await updateDoc(doc(db, 'orders', orderId), {
        status: newStatus,
      });
    } catch (err) {
      alert('Could not update order: ' + err.message);
    } finally {
      setUpdatingOrderId('');
    }
  };

  // Approve or reject a dealer application.
  const handleDealerDecision = async (dealerId, newStatus) => {
    try {
      setUpdatingDealerId(dealerId);

      await updateDoc(doc(db, 'dealers', dealerId), {
        status: newStatus,
      });

      alert(`Dealer application ${newStatus.toLowerCase()} successfully.`);
    } catch (err) {
      console.error('Dealer update error:', err);
      alert('Could not update dealer: ' + err.message);
    } finally {
      setUpdatingDealerId('');
    }
  };

  // Update customer service request status.
  const handleServiceStatusChange = async (serviceId, newStatus) => {
    try {
      setUpdatingServiceId(serviceId);

      await updateDoc(doc(db, 'serviceRequests', serviceId), {
        status: newStatus,
      });

      alert(`Service request updated to ${newStatus}.`);
    } catch (err) {
      console.error('Service status update error:', err);
      alert('Could not update service request: ' + err.message);
    } finally {
      setUpdatingServiceId('');
    }
  };

  const totalRevenue = orders.reduce(
    (total, order) => total + (Number(order.totalAmount) || 0),
    0
  );

  const pendingOrders = orders.filter(
    (order) => order.status === 'Pending'
  ).length;

  const pendingDealers = dealers.filter(
    (dealer) => dealer.status === 'Pending'
  ).length;

  const pendingServices = serviceRequests.filter(
    (request) => request.status === 'Pending'
  ).length;

  return (
    <div className="admin-layout">
      <aside className="sidebar">
        <h2>CALIFNCO</h2>
        <p className="sidebar-subtitle">Admin Panel</p>

        <nav>
          <a className="active" href="#dashboard">Dashboard</a>
          <a href="#orders">Orders</a>
          <a href="#dealers">Dealers</a>
          <a href="#products">Products</a>
          <a href="#services">Service Requests</a>
        </nav>

        <div className="sidebar-bottom">
          Califnco Management
        </div>
      </aside>

      <main className="main-content">
        <header className="topbar" id="dashboard">
          <div>
            <h1>Dashboard</h1>
            <p>Welcome to Califnco administration</p>
          </div>
          <div className="admin-profile">Administrator</div>
        </header>

        {/* DASHBOARD STATISTICS */}
        <section className="stats-grid">
          <div className="stat-card">
            <span className="stat-icon">📦</span>
            <p>Total Orders</p>
            <h2>{orders.length}</h2>
          </div>

          <div className="stat-card">
            <span className="stat-icon">⏳</span>
            <p>Pending Orders</p>
            <h2>{pendingOrders}</h2>
          </div>

          <div className="stat-card">
            <span className="stat-icon">🤝</span>
            <p>Total Dealers</p>
            <h2>{dealers.length}</h2>
          </div>

          <div className="stat-card">
            <span className="stat-icon">💰</span>
            <p>Order Value</p>
            <h2>₹{totalRevenue.toLocaleString('en-IN')}</h2>
          </div>

          <div className="stat-card">
            <span className="stat-icon">🛠️</span>
            <p>Pending Services</p>
            <h2>{pendingServices}</h2>
          </div>
        </section>

        {/* CUSTOMER ORDERS */}
        <section className="content-card" id="orders">
          <div className="section-heading">
            <div>
              <h2>Customer Orders</h2>
              <p>Live orders from Firebase Firestore</p>
            </div>
          </div>

          {loading && <p>Loading orders...</p>}
          {error && <p style={{ color: 'red' }}>{error}</p>}

          {!loading && !error && orders.length === 0 && (
            <p>No orders found.</p>
          )}

          {!loading && !error && orders.length > 0 && (
            <div className="table-wrapper">
              <table>
                <thead>
                  <tr>
                    <th>Order ID</th>
                    <th>Products</th>
                    <th>Quantity</th>
                    <th>Amount</th>
                    <th>Status</th>
                  </tr>
                </thead>

                <tbody>
                  {orders.map((order) => {
                    const items = Array.isArray(order.items)
                      ? order.items
                      : [];

                    const productNames = items
                      .map((item) => item.productName)
                      .join(', ');

                    const quantity = items.reduce(
                      (sum, item) =>
                        sum + (Number(item.quantity) || 0),
                      0
                    );

                    return (
                      <tr key={order.id}>
                        <td title={order.id}>
                          {order.id.slice(0, 8)}
                        </td>

                        <td>{productNames || 'N/A'}</td>

                        <td>{quantity}</td>

                        <td>
                          ₹{(Number(order.totalAmount) || 0)
                            .toLocaleString('en-IN')}
                        </td>

                        <td>
                          <select
                            value={order.status || 'Pending'}
                            disabled={updatingOrderId === order.id}
                            onChange={(event) =>
                              handleStatusChange(
                                order.id,
                                event.target.value
                              )
                            }
                          >
                            <option value="Pending">Pending</option>
                            <option value="Processing">Processing</option>
                            <option value="Shipped">Shipped</option>
                            <option value="Delivered">Delivered</option>
                            <option value="Cancelled">Cancelled</option>
                          </select>

                          {updatingOrderId === order.id && ' Saving...'}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </section>

        {/* DEALER MANAGEMENT */}
        <section className="content-card" id="dealers">
          <div className="section-heading">
            <div>
              <h2>Dealer Applications</h2>
              <p>
                {pendingDealers} applications waiting for approval
              </p>
            </div>
          </div>

          {dealerLoading && <p>Loading dealer applications...</p>}

          {dealerError && (
            <p style={{ color: 'red' }}>
              Could not load dealers: {dealerError}
            </p>
          )}

          {!dealerLoading && !dealerError && dealers.length === 0 && (
            <p>No dealer applications found yet.</p>
          )}

          {!dealerLoading && !dealerError && dealers.length > 0 && (
            <div className="table-wrapper">
              <table>
                <thead>
                  <tr>
                    <th>Dealer Name</th>
                    <th>Email</th>
                    <th>Phone</th>
                    <th>Status</th>
                    <th>Action</th>
                  </tr>
                </thead>

                <tbody>
                  {dealers.map((dealer) => (
                    <tr key={dealer.id}>
                      <td>
                        {dealer.businessName ||
                          dealer.companyName ||
                          dealer.name ||
                          'Not provided'}
                      </td>

                      <td>{dealer.email || 'Not provided'}</td>

                      <td>{dealer.phone || 'Not provided'}</td>

                      <td>{dealer.status || 'Pending'}</td>

                      <td>
                        {dealer.status === 'Approved' ? (
                          <span>Approved ✓</span>
                        ) : dealer.status === 'Rejected' ? (
                          <span>Rejected</span>
                        ) : (
                          <div style={{
                            display: 'flex',
                            gap: '6px',
                            flexWrap: 'wrap',
                          }}>
                            <button
                              disabled={updatingDealerId === dealer.id}
                              onClick={() =>
                                handleDealerDecision(
                                  dealer.id,
                                  'Approved'
                                )
                              }
                            >
                              Approve
                            </button>

                            <button
                              disabled={updatingDealerId === dealer.id}
                              onClick={() =>
                                handleDealerDecision(
                                  dealer.id,
                                  'Rejected'
                                )
                              }
                            >
                              Reject
                            </button>
                          </div>
                        )}

                        {updatingDealerId === dealer.id && ' Saving...'}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </section>

        {/* SERVICE DESK */}
        <section className="content-card" id="services">
          <div className="section-heading">
            <div>
              <h2>Service Desk</h2>
              <p>
                {pendingServices} service requests waiting for attention
              </p>
            </div>
          </div>

          {serviceLoading && <p>Loading service requests...</p>}

          {serviceError && (
            <p style={{ color: 'red' }}>
              Could not load service requests: {serviceError}
            </p>
          )}

          {!serviceLoading &&
            !serviceError &&
            serviceRequests.length === 0 && (
              <p>No service requests found yet.</p>
            )}

          {!serviceLoading &&
            !serviceError &&
            serviceRequests.length > 0 && (
              <div className="table-wrapper">
                <table>
                  <thead>
                    <tr>
                      <th>Request ID</th>
                      <th>Customer</th>
                      <th>Phone</th>
                      <th>Purifier Model</th>
                      <th>Issue</th>
                      <th>Preferred Date</th>
                      <th>Status</th>
                    </tr>
                  </thead>

                  <tbody>
                    {serviceRequests.map((request) => (
                      <tr key={request.id}>
                        <td title={request.id}>
                          {request.id.slice(0, 8)}
                        </td>

                        <td>
                          {request.customerName || 'Not provided'}
                        </td>

                        <td>
                          {request.phone || 'Not provided'}
                        </td>

                        <td>
                          {request.productModel || 'Not provided'}
                        </td>

                        <td>
                          {request.issue || 'Not provided'}
                        </td>

                        <td>
                          {request.preferredDate || 'Not selected'}
                        </td>

                        <td>
                          <select
                            value={request.status || 'Pending'}
                            disabled={updatingServiceId === request.id}
                            onChange={(event) =>
                              handleServiceStatusChange(
                                request.id,
                                event.target.value
                              )
                            }
                          >
                            <option value="Pending">Pending</option>
                            <option value="Scheduled">Scheduled</option>
                            <option value="In Progress">In Progress</option>
                            <option value="Completed">Completed</option>
                            <option value="Cancelled">Cancelled</option>
                          </select>

                          {updatingServiceId === request.id && ' Saving...'}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
        </section>

        <footer>© 2026 Califnco. Admin Dashboard.</footer>
      </main>
    </div>
  );
}

export default App;
