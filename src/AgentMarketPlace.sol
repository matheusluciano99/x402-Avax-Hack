// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AgentIdentityRegistry} from "./AgentIdentityRegistry.sol";
import {AgentReputationRegistry} from "./AgentReputationRegistry.sol";

/**
 * @title AgentMarketplace
 * @notice Marketplace for AI agent services with x402 payment integration
 * @dev Connects identity and reputation registries for service discovery
 */
contract AgentMarketplace {
    AgentIdentityRegistry public immutable identityRegistry;
    AgentReputationRegistry public immutable reputationRegistry;
    
    struct ServiceListing {
        uint256 agentId;
        string serviceType;       // e.g., "data-analysis", "trading-bot"
        string description;
        uint256 pricePerCall;     // In USD cents (e.g., 5 = $0.05)
        string apiEndpoint;       // Agent's API endpoint
        string[] capabilities;    // List of capabilities
        bool isActive;
        uint256 listedAt;
        uint256 totalCalls;       // Track usage
    }
    
    // agentId => ServiceListing
    mapping(uint256 => ServiceListing) public listings;
    
    // serviceType => array of agentIds
    mapping(string => uint256[]) public servicesByType;
    
    // Track all active listings
    uint256[] public activeListings;
    
    // Events
    event ServiceListed(
        uint256 indexed agentId,
        string serviceType,
        uint256 pricePerCall,
        string apiEndpoint
    );
    
    event ServiceUpdated(
        uint256 indexed agentId,
        uint256 newPrice,
        string newApiEndpoint
    );
    
    event ServiceDeactivated(uint256 indexed agentId);
    event ServiceReactivated(uint256 indexed agentId);
    
    event ServiceCalled(
        uint256 indexed agentId,
        address indexed caller,
        uint256 timestamp
    );
    
    // Errors
    error NotAgentOwner(uint256 agentId);
    error AgentNotActive(uint256 agentId);
    error ServiceAlreadyListed(uint256 agentId);
    error ServiceNotListed(uint256 agentId);
    error InvalidPrice();
    error InvalidEndpoint();
    
    constructor(
        address _identityRegistry,
        address _reputationRegistry
    ) {
        identityRegistry = AgentIdentityRegistry(_identityRegistry);
        reputationRegistry = AgentReputationRegistry(_reputationRegistry);
    }
    
    /**
     * @notice List a service on the marketplace
     * @param agentId The agent ID
     * @param serviceType Type of service
     * @param description Service description
     * @param pricePerCall Price in USD cents
     * @param apiEndpoint Agent's API endpoint
     * @param capabilities Array of capability strings
     */
    function listService(
        uint256 agentId,
        string calldata serviceType,
        string calldata description,
        uint256 pricePerCall,
        string calldata apiEndpoint,
        string[] calldata capabilities
    ) external {
        if (identityRegistry.ownerOf(agentId) != msg.sender) {
            revert NotAgentOwner(agentId);
        }
        if (!identityRegistry.isAgentActive(agentId)) {
            revert AgentNotActive(agentId);
        }
        if (listings[agentId].isActive) {
            revert ServiceAlreadyListed(agentId);
        }
        if (pricePerCall == 0) revert InvalidPrice();
        if (bytes(apiEndpoint).length == 0) revert InvalidEndpoint();
        
        listings[agentId] = ServiceListing({
            agentId: agentId,
            serviceType: serviceType,
            description: description,
            pricePerCall: pricePerCall,
            apiEndpoint: apiEndpoint,
            capabilities: capabilities,
            isActive: true,
            listedAt: block.timestamp,
            totalCalls: 0
        });
        
        servicesByType[serviceType].push(agentId);
        activeListings.push(agentId);
        
        emit ServiceListed(agentId, serviceType, pricePerCall, apiEndpoint);
    }
    
    /**
     * @notice Update service pricing and endpoint
     * @param agentId The agent ID
     * @param newPrice New price in USD cents
     * @param newApiEndpoint New API endpoint
     */
    function updateService(
        uint256 agentId,
        uint256 newPrice,
        string calldata newApiEndpoint
    ) external {
        if (identityRegistry.ownerOf(agentId) != msg.sender) {
            revert NotAgentOwner(agentId);
        }
        if (!listings[agentId].isActive) {
            revert ServiceNotListed(agentId);
        }
        
        if (newPrice > 0) {
            listings[agentId].pricePerCall = newPrice;
        }
        if (bytes(newApiEndpoint).length > 0) {
            listings[agentId].apiEndpoint = newApiEndpoint;
        }
        
        emit ServiceUpdated(agentId, newPrice, newApiEndpoint);
    }
    
    /**
     * @notice Deactivate a service listing
     * @param agentId The agent ID
     */
    function deactivateService(uint256 agentId) external {
        if (identityRegistry.ownerOf(agentId) != msg.sender) {
            revert NotAgentOwner(agentId);
        }
        
        listings[agentId].isActive = false;
        _removeFromActiveListings(agentId);
        
        emit ServiceDeactivated(agentId);
    }
    
    /**
     * @notice Reactivate a service listing
     * @param agentId The agent ID
     */
    function reactivateService(uint256 agentId) external {
        if (identityRegistry.ownerOf(agentId) != msg.sender) {
            revert NotAgentOwner(agentId);
        }
        if (!identityRegistry.isAgentActive(agentId)) {
            revert AgentNotActive(agentId);
        }
        
        listings[agentId].isActive = true;
        activeListings.push(agentId);
        
        emit ServiceReactivated(agentId);
    }
    
    /**
     * @notice Record a service call (called by x402 facilitator)
     * @param agentId The agent ID
     * @param caller Address of the caller
     */
    function recordServiceCall(uint256 agentId, address caller) external {
        // In production, add access control for x402 facilitator
        listings[agentId].totalCalls++;
        emit ServiceCalled(agentId, caller, block.timestamp);
    }
    
    /**
     * @notice Get service listing details
     * @param agentId The agent ID
     * @return Service listing struct
     */
    function getServiceListing(uint256 agentId) external view returns (ServiceListing memory) {
        return listings[agentId];
    }
    
    /**
     * @notice Get all active service listings
     * @return Array of agent IDs with active listings
     */
    function getActiveListings() external view returns (uint256[] memory) {
        return activeListings;
    }
    
    /**
     * @notice Get services by type
     * @param serviceType The service type to filter by
     * @return Array of agent IDs
     */
    function getServicesByType(string calldata serviceType) external view returns (uint256[] memory) {
        return servicesByType[serviceType];
    }
    
    /**
     * @notice Get enriched service info (with reputation)
     * @param agentId The agent ID
     * @return listing Service listing
     * @return averageScore Agent's reputation score
     * @return totalFeedbacks Total feedback count
     */
    function getEnrichedServiceInfo(uint256 agentId) external view returns (
        ServiceListing memory listing,
        uint256 averageScore,
        uint256 totalFeedbacks
    ) {
        listing = listings[agentId];
        averageScore = reputationRegistry.getAverageScore(agentId);
        totalFeedbacks = reputationRegistry.getFeedbackCount(agentId);
        
        return (listing, averageScore, totalFeedbacks);
    }
    
    /**
     * @notice Get top rated services by type
     * @param serviceType The service type
     * @param minScore Minimum reputation score
     * @return Array of qualified agent IDs
     */
    function getTopRatedServices(
        string calldata serviceType,
        uint256 minScore
    ) external view returns (uint256[] memory) {
        uint256[] memory agentIds = servicesByType[serviceType];
        uint256 count = 0;
        
        // Count qualified agents
        for (uint256 i = 0; i < agentIds.length; i++) {
            if (
                listings[agentIds[i]].isActive &&
                reputationRegistry.getAverageScore(agentIds[i]) >= minScore
            ) {
                count++;
            }
        }
        
        // Build result array
        uint256[] memory result = new uint256[](count);
        uint256 index = 0;
        
        for (uint256 i = 0; i < agentIds.length; i++) {
            if (
                listings[agentIds[i]].isActive &&
                reputationRegistry.getAverageScore(agentIds[i]) >= minScore
            ) {
                result[index] = agentIds[i];
                index++;
            }
        }
        
        return result;
    }
    
    /**
     * @notice Internal helper to remove from active listings
     * @param agentId The agent ID to remove
     */
    function _removeFromActiveListings(uint256 agentId) internal {
        for (uint256 i = 0; i < activeListings.length; i++) {
            if (activeListings[i] == agentId) {
                activeListings[i] = activeListings[activeListings.length - 1];
                activeListings.pop();
                break;
            }
        }
    }
}